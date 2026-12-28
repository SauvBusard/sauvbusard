import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../i18n/strings.g.dart';
import '../api/models.dart';
import '../auth/session.dart';
import '../db/db_provider.dart';
import '../device/providers.dart';
import '../qa/qa_id.dart';
import 'sync_service.dart';
import 'video_progress.dart';

enum SyncPhase { idle, syncing, upToDate, failed }

enum SyncNotice { conflict, photoRefused }

abstract class SyncEngine {
  Future<void> syncNow();
}

class SyncPhaseNotifier extends Notifier<SyncPhase> {
  @override
  SyncPhase build() => SyncPhase.idle;

  void set(SyncPhase phase) => state = phase;
}

final syncPhaseProvider = NotifierProvider<SyncPhaseNotifier, SyncPhase>(
  SyncPhaseNotifier.new,
);

final syncAutoStartProvider = Provider<bool>((ref) => true);

final syncDebounceProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 5),
);

void showSyncNotice(SyncNotice notice) {
  final context = rootNavigatorKey.currentContext;
  if (context == null) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final (key, text) = switch (notice) {
    SyncNotice.conflict => ('sync.conflict_notice', t.sync.conflict_notice),
    SyncNotice.photoRefused => ('sync.photo_refused', t.sync.photo_refused),
  };
  messenger.showSnackBar(SnackBar(content: QaId(key, child: Text(text))));
}

final syncServiceProvider = Provider<SyncService>((ref) {
  final service = SyncService(
    api: ref.watch(apiClientProvider),
    db: ref.watch(appDatabaseProvider),
    clock: ref.watch(clockProvider),
    canSync: () {
      final session = ref.read(sessionProvider);
      return session is SessionSignedIn &&
          !session.consentRequired &&
          !session.user.termsRequired &&
          !session.user.isPending &&
          !session.user.deletionPending;
    },
    isOnline: () => ref.read(connectivityProvider).isOnline(),
    onPhase: (phase) => ref.read(syncPhaseProvider.notifier).set(phase),
    onNotice: showSyncNotice,
    onVideoProgress: (id, progress) =>
        ref.read(videoUploadProgressProvider.notifier).update(id, progress),
    onTermsRequired: () => ref.read(sessionProvider.notifier).refreshMe(),
    onDiagnostic: (entry) =>
        unawaited(ref.read(diagnosticJournalProvider).record('sync', entry)),
  );
  ref.onDispose(service.dispose);
  return service;
});

final syncEngineProvider = Provider<SyncEngine>(
  (ref) => ref.watch(syncServiceProvider),
);

final syncCoordinatorProvider = Provider<void>((ref) {
  if (!ref.watch(syncAutoStartProvider)) return;
  final engine = ref.watch(syncEngineProvider);
  final debounce = ref.watch(syncDebounceProvider);
  Timer? timer;
  var lastCount = 0;
  final sub = ref.read(outboxDaoProvider).watchCount().listen((count) {
    if (count > lastCount) {
      timer?.cancel();
      timer = Timer(debounce, () => engine.syncNow());
    }
    lastCount = count;
  });
  ref.listen(currentUserProvider, (previous, next) {
    bool waits(Me? user) =>
        user == null ||
        user.isPending ||
        user.deletionPending ||
        user.termsRequired;
    final wasWaiting = previous == null || waits(previous);
    final waiting = waits(next);
    if (wasWaiting && !waiting) engine.syncNow();
  });
  ref.listen(onlineProvider, (previous, next) {
    if (previous?.value == false && next.value == true) engine.syncNow();
  });
  ref.onDispose(() {
    timer?.cancel();
    sub.cancel();
  });
  Future<void>.microtask(() => engine.syncNow());
});

final syncStatusProvider = StreamProvider<int>((ref) {
  ref.watch(syncCoordinatorProvider);
  final db = ref.watch(appDatabaseProvider);
  return db
      .customSelect(
        'SELECT (SELECT COUNT(*) FROM outbox) + '
        '(SELECT COUNT(*) FROM photos_local WHERE uploaded_at IS NULL AND deleted_at IS NULL) + '
        '(SELECT COUNT(*) FROM videos_local WHERE ready_at IS NULL AND deleted_at IS NULL) AS n',
        readsFrom: {db.outbox, db.photosLocal, db.videosLocal},
      )
      .watchSingle()
      .map((row) => row.read<int>('n'));
});

const _refusedTables = <String>[
  'observations',
  'nests',
  'nest_visits',
  'nest_chicks',
  'field_days',
];

final syncRefusedProvider = StreamProvider<int>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final counts = _refusedTables
      .map(
        (table) =>
            '(SELECT COUNT(*) FROM $table WHERE sync_error IS NOT NULL '
            'AND deleted_at IS NULL AND id NOT IN (SELECT entity_id FROM outbox))',
      )
      .join(' + ');
  return db
      .customSelect(
        'SELECT $counts AS n',
        readsFrom: {
          db.observations,
          db.nests,
          db.nestVisits,
          db.nestChicks,
          db.fieldDays,
          db.outbox,
        },
      )
      .watchSingle()
      .map((row) => row.read<int>('n'));
});
