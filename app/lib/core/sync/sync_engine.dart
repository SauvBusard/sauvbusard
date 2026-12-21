import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/db_provider.dart';

enum SyncPhase { idle, syncing, upToDate, failed }

abstract class SyncEngine {
  Future<void> syncNow();
}

class SyncPhaseNotifier extends Notifier<SyncPhase> {
  @override
  SyncPhase build() => SyncPhase.idle;

  void set(SyncPhase phase) => state = phase;
}

final syncPhaseProvider =
    NotifierProvider<SyncPhaseNotifier, SyncPhase>(SyncPhaseNotifier.new);

class StubSyncEngine implements SyncEngine {
  StubSyncEngine(this._ref);

  final Ref _ref;

  @override
  Future<void> syncNow() async {
    _ref.read(syncPhaseProvider.notifier).set(SyncPhase.upToDate);
  }
}

final syncEngineProvider = Provider<SyncEngine>((ref) => StubSyncEngine(ref));

final syncStatusProvider = StreamProvider<int>(
  (ref) => ref.watch(outboxDaoProvider).watchCount(),
);
