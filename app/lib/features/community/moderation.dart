import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/device/providers.dart';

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

  @override
  BlocksState build() {
    ref.listen(onlineProvider, (previous, next) {
      if (next.value == true) unawaited(flush());
    });
    Future<void>.microtask(refresh);
    return const BlocksState();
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
    if (_flushing) return;
    _flushing = true;
    try {
      final api = ref.read(apiClientProvider);
      for (final id in [...state.pendingBlocks]) {
        try {
          await api.put('/me/blocks/$id', (d) => d);
          state = BlocksState(
            users: state.users,
            pendingBlocks: {...state.pendingBlocks}..remove(id),
          );
        } on ApiException catch (e) {
          if (e.isNetwork) return;
          _drop(id);
        }
      }
      for (final id in [..._pendingUnblocks]) {
        try {
          await api.delete('/me/blocks/$id', (d) => d);
          _pendingUnblocks.remove(id);
        } on ApiException catch (e) {
          if (e.isNetwork) return;
          _pendingUnblocks.remove(id);
        }
      }
      for (final pending in [..._pendingReports]) {
        try {
          await api.post('/reports', (d) => d, body: pending.body);
          _pendingReports.remove(pending);
        } on ApiException catch (e) {
          if (e.isNetwork) return;
          _pendingReports.remove(pending);
        }
      }
    } finally {
      _flushing = false;
    }
  }
}

final blocksProvider = NotifierProvider<BlocksNotifier, BlocksState>(
  BlocksNotifier.new,
);
