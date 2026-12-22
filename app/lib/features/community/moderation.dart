import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/sync/sync_engine.dart' show SyncPhase, syncPhaseProvider;

enum ReportTarget { observation, nest, photo, video, user }

enum ReportOutcome { sent, queued, rateLimited, own, failed }

enum BlockOutcome { done, queued, failed }

const defaultReportReasons = [
  'inappropriate',
  'harassment',
  'personal_data',
  'false_data',
  'spam',
  'other',
];

const pendingModerationPref = 'pending_moderation';
const _maxPendingReports = 50;
const _maxPendingBlocks = 200;

class _PendingReport {
  const _PendingReport(this.body);

  final Map<String, Object?> body;
}

class BlocksState {
  const BlocksState({this.users = const {}, this.pendingBlocks = const {}});

  final Map<String, String?> users;
  final Set<String> pendingBlocks;

  bool isBlocked(String? userId) => userId != null && users.containsKey(userId);
}

class BlocksNotifier extends Notifier<BlocksState> {
  final _pendingReports = <_PendingReport>[];
  final _pendingUnblocks = <String>{};
  bool _flushing = false;
  bool _flushAgain = false;

  @override
  BlocksState build() {
    ref.listen(onlineProvider, (previous, next) {
      if (next.value == true) unawaited(flush());
    });
    ref.listen(syncPhaseProvider, (previous, next) {
      if (next == SyncPhase.syncing) unawaited(flush());
    });
    Future<void>.microtask(_start);
    return const BlocksState();
  }

  Future<void> _start() async {
    await _restore();
    await refresh();
    if (ref.read(onlineProvider).value != false) await flush();
  }

  Future<void> _restore() async {
    try {
      final raw = await ref.read(kvDaoProvider).pref(pendingModerationPref);
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final me = ref.read(currentUserProvider)?.id;
      if (json['user'] != me) {
        if (me != null) await ref.read(kvDaoProvider).removePref(pendingModerationPref);
        return;
      }
      final restoredReports = [
        for (final r in (json['reports'] as List<dynamic>? ?? const []))
          _PendingReport(Map<String, Object?>.from(r as Map)),
      ];
      final restoredBlocks = Map<String, String?>.from(
        json['blocks'] as Map? ?? const {},
      );
      final restoredUnblocks = [
        for (final id in (json['unblocks'] as List<dynamic>? ?? const []))
          id as String,
      ];
      final known = {for (final r in _pendingReports) r.body['id']};
      _pendingReports.insertAll(0, [
        for (final r in restoredReports)
          if (!known.contains(r.body['id'])) r,
      ]);
      _pendingUnblocks.addAll(restoredUnblocks);
      state = BlocksState(
        users: {...restoredBlocks, ...state.users},
        pendingBlocks: {...restoredBlocks.keys, ...state.pendingBlocks},
      );
    } on Object {
      await ref.read(kvDaoProvider).removePref(pendingModerationPref);
    }
  }

  void _persist() {
    while (_pendingReports.length > _maxPendingReports) {
      _pendingReports.removeAt(0);
    }
    final kv = ref.read(kvDaoProvider);
    final blocks = state.pendingBlocks.toList();
    final keptBlocks = blocks.length > _maxPendingBlocks
        ? blocks.sublist(blocks.length - _maxPendingBlocks)
        : blocks;
    final unblocks = _pendingUnblocks.toList();
    final keptUnblocks = unblocks.length > _maxPendingBlocks
        ? unblocks.sublist(unblocks.length - _maxPendingBlocks)
        : unblocks;
    if (_pendingReports.isEmpty && keptBlocks.isEmpty && keptUnblocks.isEmpty) {
      unawaited(kv.removePref(pendingModerationPref));
      return;
    }
    unawaited(
      kv.setPref(
        pendingModerationPref,
        jsonEncode({
          'user': ref.read(currentUserProvider)?.id,
          'reports': [for (final r in _pendingReports) r.body],
          'blocks': {for (final id in keptBlocks) id: state.users[id]},
          'unblocks': keptUnblocks,
        }),
      ),
    );
  }

  Future<void> refresh() async {
    try {
      final list = await ref
          .read(apiClientProvider)
          .get('/me/blocks', (d) => d is List<dynamic> ? d : const []);
      final users = <String, String?>{
        for (final b in list.cast<Map<String, dynamic>>())
          b['user_id'] as String: b['pseudonym'] as String?,
      };
      for (final id in state.pendingBlocks) {
        users.putIfAbsent(id, () => state.users[id]);
      }
      for (final id in _pendingUnblocks) {
        users.remove(id);
      }
      state = BlocksState(users: users, pendingBlocks: state.pendingBlocks);
    } on ApiException {
      return;
    }
  }

  Future<BlockOutcome> block(String userId, String? pseudonym) async {
    _pendingUnblocks.remove(userId);
    state = BlocksState(
      users: {...state.users, userId: pseudonym},
      pendingBlocks: state.pendingBlocks,
    );
    try {
      await ref
          .read(apiClientProvider)
          .put('/me/blocks/$userId', (d) => d);
      return BlockOutcome.done;
    } on ApiException catch (e) {
      if (e.isNetwork) {
        state = BlocksState(
          users: state.users,
          pendingBlocks: {...state.pendingBlocks, userId},
        );
        _persist();
        return BlockOutcome.queued;
      }
      _drop(userId);
      return BlockOutcome.failed;
    }
  }

  Future<BlockOutcome> unblock(String userId) async {
    final wasPending = state.pendingBlocks.contains(userId);
    _drop(userId);
    if (wasPending) return BlockOutcome.done;
    try {
      await ref.read(apiClientProvider).delete('/me/blocks/$userId', (d) => d);
      return BlockOutcome.done;
    } on ApiException catch (e) {
      if (e.isNetwork) {
        _pendingUnblocks.add(userId);
        _persist();
        return BlockOutcome.queued;
      }
      await refresh();
      return BlockOutcome.failed;
    }
  }

  void _drop(String userId) {
    state = BlocksState(
      users: {...state.users}..remove(userId),
      pendingBlocks: {...state.pendingBlocks}..remove(userId),
    );
    _persist();
  }

  Future<ReportOutcome> report({
    required ReportTarget target,
    required String targetId,
    required String reason,
    String? comment,
  }) async {
    final body = <String, Object?>{
      'id': const Uuid().v7(),
      'target_type': target.name,
      'target_id': targetId,
      'reason': reason,
      if (comment != null && comment.trim().isNotEmpty)
        'comment': comment.trim(),
    };
    try {
      await ref.read(apiClientProvider).post('/reports', (d) => d, body: body);
      return ReportOutcome.sent;
    } on ApiException catch (e) {
      if (e.isNetwork) {
        _pendingReports.add(_PendingReport(body));
        _persist();
        return ReportOutcome.queued;
      }
      return switch (e.status) {
        429 => ReportOutcome.rateLimited,
        422 => ReportOutcome.own,
        _ => ReportOutcome.failed,
      };
    }
  }

  Future<void> flush() async {
    if (_flushing) {
      _flushAgain = true;
      return;
    }
    _flushing = true;
    try {
      do {
        _flushAgain = false;
      } while (!await _flushOnce() && _flushAgain && ref.mounted);
    } finally {
      _flushing = false;
    }
  }

  Future<bool> _flushOnce() async {
    final api = ref.read(apiClientProvider);
    for (final id in [...state.pendingBlocks]) {
      try {
        await api.put('/me/blocks/$id', (d) => d);
        state = BlocksState(
          users: state.users,
          pendingBlocks: {...state.pendingBlocks}..remove(id),
        );
        _persist();
      } on ApiException catch (e) {
        if (e.isNetwork) return false;
        _drop(id);
      }
    }
    for (final id in [..._pendingUnblocks]) {
      try {
        await api.delete('/me/blocks/$id', (d) => d);
        _pendingUnblocks.remove(id);
        _persist();
      } on ApiException catch (e) {
        if (e.isNetwork) return false;
        _pendingUnblocks.remove(id);
        _persist();
      }
    }
    for (final pending in [..._pendingReports]) {
      try {
        await api.post('/reports', (d) => d, body: pending.body);
        _pendingReports.remove(pending);
        _persist();
      } on ApiException catch (e) {
        if (e.isNetwork) return false;
        _pendingReports.remove(pending);
        _persist();
      }
    }
    return true;
  }
}

final blocksProvider = NotifierProvider<BlocksNotifier, BlocksState>(
  BlocksNotifier.new,
);
