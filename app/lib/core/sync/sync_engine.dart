import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../features/feedback/feedback_queue.dart';
import '../../i18n/strings.g.dart';
import '../api/models.dart';
import '../auth/session.dart';
import '../db/db_provider.dart';
import '../device/providers.dart';
import '../log/app_log.dart';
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

  void set(SyncPhase phase) {
    if (phase != state) AppLog.instance.add('I', 'sync ${phase.name}');
    state = phase;
  }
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
  );
  ref.onDispose(service.dispose);
  return service;
});

final syncEngineProvider = Provider<SyncEngine>(
  (ref) => ref.watch(syncServiceProvider),
);

final syncCoordinatorProvider = Provider<void>((ref) {
  if (!ref.watch(syncAutoStartProvider)) return;
  ref.watch(feedbackFlushProvider);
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
  return ref.watch(outboxDaoProvider).watchCount();
});
