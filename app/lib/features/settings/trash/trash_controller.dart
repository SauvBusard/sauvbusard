import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/models.dart';
import '../../../core/api/problem.dart';
import '../../../core/auth/session.dart';
import '../../../core/db/db_provider.dart';
import '../../../core/sync/sync_engine.dart';
import 'trash_local.dart';

enum TrashOutcome { done, needsParent, offline, failed }

class TrashState {
  const TrashState({
    this.items = const [],
    this.nextCursor,
    this.busy = const {},
    this.loadingMore = false,
    this.emptying = false,
  });

  final List<TrashItem> items;
  final String? nextCursor;
  final Set<String> busy;
  final bool loadingMore;
  final bool emptying;

  TrashState copyWith({
    List<TrashItem>? items,
    String? nextCursor,
    bool clearCursor = false,
    Set<String>? busy,
    bool? loadingMore,
    bool? emptying,
  }) => TrashState(
    items: items ?? this.items,
    nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
    busy: busy ?? this.busy,
    loadingMore: loadingMore ?? this.loadingMore,
    emptying: emptying ?? this.emptying,
  );
}

class TrashController extends AsyncNotifier<TrashState> {
  @override
  Future<TrashState> build() async {
    final page = await ref.read(apiClientProvider).myTrash();
    return TrashState(items: page.items, nextCursor: page.nextCursor);
  }

  TrashState get _current => state.requireValue;

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null || current.nextCursor == null || current.loadingMore) {
      return;
    }
    state = AsyncData(current.copyWith(loadingMore: true));
    try {
      final page = await ref
          .read(apiClientProvider)
          .myTrash(cursor: current.nextCursor);
      state = AsyncData(
        _current.copyWith(
          items: [..._current.items, ...page.items],
          nextCursor: page.nextCursor,
          clearCursor: page.nextCursor == null,
          loadingMore: false,
        ),
      );
    } on ApiException {
      state = AsyncData(_current.copyWith(loadingMore: false));
    }
  }

  Future<TrashOutcome> restore(TrashItem item) async {
    final outcome = await _act(item, () async {
      await ref.read(apiClientProvider).restoreFromTrash(item.type, item.id);
    });
    if (outcome == TrashOutcome.done) {
      await ref.read(syncEngineProvider).syncNow();
    }
    return outcome;
  }

  Future<TrashOutcome> purge(TrashItem item) async {
    final outcome = await _act(item, () async {
      await ref.read(apiClientProvider).purgeFromTrash(item.type, item.id);
      await forgetTrashedItem(ref.read(appDatabaseProvider), item);
    });
    return outcome;
  }

  Future<TrashOutcome> emptyAll() async {
    final current = state.value;
    if (current == null || current.emptying) return TrashOutcome.failed;
    state = AsyncData(current.copyWith(emptying: true));
    try {
      await ref.read(apiClientProvider).emptyMyTrash();
      await forgetAllTrashed(ref.read(appDatabaseProvider));
      state = const AsyncData(TrashState());
      return TrashOutcome.done;
    } on ApiException catch (e) {
      state = AsyncData(_current.copyWith(emptying: false));
      return _outcome(e);
    }
  }

  Future<TrashOutcome> _act(
    TrashItem item,
    Future<void> Function() call,
  ) async {
    final current = state.value;
    if (current == null || current.busy.contains(item.id)) {
      return TrashOutcome.failed;
    }
    state = AsyncData(current.copyWith(busy: {...current.busy, item.id}));
    try {
      await call();
      state = AsyncData(
        _current.copyWith(
          items: [
            for (final i in _current.items)
              if (i.id != item.id) i,
          ],
          busy: {..._current.busy}..remove(item.id),
        ),
      );
      return TrashOutcome.done;
    } on ApiException catch (e) {
      if (e.status == 404) {
        state = AsyncData(
          _current.copyWith(
            items: [
              for (final i in _current.items)
                if (i.id != item.id) i,
            ],
            busy: {..._current.busy}..remove(item.id),
          ),
        );
        return TrashOutcome.done;
      }
      state = AsyncData(
        _current.copyWith(busy: {..._current.busy}..remove(item.id)),
      );
      return _outcome(e);
    }
  }

  TrashOutcome _outcome(ApiException e) {
    if (e.isNetwork) return TrashOutcome.offline;
    if (e.status == 422) return TrashOutcome.needsParent;
    return TrashOutcome.failed;
  }
}

final trashProvider =
    AsyncNotifierProvider.autoDispose<TrashController, TrashState>(
      TrashController.new,
      retry: (_, _) => null,
    );
