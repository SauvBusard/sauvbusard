import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/sync/video_progress.dart';
import 'package:sauvbusard/core/sync/video_upload.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import '../observations/obs_test_support.dart';

const _id = '018f4444-0000-7000-8000-000000000001';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('editing shows unsent photos, server photos and the video state', (tester) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await db.observationsDao.saveLocal(observationRow(_id), now: DateTime.utc(2026, 6, 15, 8));
    await db.into(db.photosLocal).insert(
      PhotosLocalCompanion.insert(
        id: 'p-wait',
        observationId: const Value(_id),
        data: Value(fieldPhoto(0)),
        createdAt: DateTime.utc(2026, 6, 15, 8),
      ),
    );
    await db.into(db.photosLocal).insert(
      PhotosLocalCompanion.insert(
        id: 'p-server',
        observationId: const Value(_id),
        uploadedAt: Value(DateTime.utc(2026, 6, 15, 9)),
        urlThumb: const Value('/api/v1/photos/p-server?size=thumb'),
        createdAt: DateTime.utc(2026, 6, 15, 9),
      ),
    );
    await db.into(db.videosLocal).insert(
      VideosLocalCompanion.insert(
        id: 'v1',
        observationId: const Value(_id),
        durationMs: const Value(8000),
        syncError: const Value('video_too_long'),
        urlPosterThumb: const Value('/api/v1/videos/v1/poster?size=thumb'),
        createdAt: DateTime.utc(2026, 6, 15, 8),
      ),
    );
    final app = FeatureApp(db, (o) async => (status: 404, body: <String, Object?>{}));
    await app.open(tester, '/observations/$_id/edit');
    await tester.ensureVisible(qa(CaptureKeys.videoThumb));
    await tester.pump();

    expect(qa(CaptureKeys.photoThumb(0)), findsOneWidget);
    expect(qa(CaptureKeys.photoWaiting(0)), findsOneWidget);
    expect(qa(CaptureKeys.photoThumb(1)), findsOneWidget);
    expect(qa(CaptureKeys.photoWaiting(1)), findsNothing);
    expect(
      find.descendant(
        of: qa(CaptureKeys.videoSync),
        matching: find.textContaining('Vidéo refusée : durée supérieure à 30 secondes'),
      ),
      findsOneWidget,
    );

    await tester.tap(qa(CaptureKeys.videoSyncRemove));
    await settle(tester);
    expect(qa(CaptureKeys.videoThumb), findsNothing);
    expect(qa(CaptureKeys.videoSync), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('a video being sent shows its progress on the tile', (tester) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await db.observationsDao.saveLocal(observationRow(_id), now: DateTime.utc(2026, 6, 15, 8));
    await db.into(db.videosLocal).insert(
      VideosLocalCompanion.insert(
        id: 'v1',
        observationId: const Value(_id),
        durationMs: const Value(8000),
        createdAt: DateTime.utc(2026, 6, 15, 8),
      ),
    );
    final app = FeatureApp(db, (o) async => (status: 404, body: <String, Object?>{}));
    await app.open(tester, '/observations/$_id/edit');
    app.container(tester).read(videoUploadProgressProvider.notifier).update(
      'v1',
      const VideoUploadProgress(sent: 3, total: 4),
    );
    await settle(tester);
    expect(find.text('Envoi de la vidéo : 75 %'), findsWidgets);
    await disposeApp(tester);
  });

  testWidgets('closing an edited observation asks before dropping the changes', (tester) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await db.observationsDao.saveLocal(observationRow(_id), now: DateTime.utc(2026, 6, 15, 8));
    final app = FeatureApp(db, (o) async => (status: 404, body: <String, Object?>{}));
    await app.open(tester, '/observations/$_id');
    app.container(tester).read(routerProvider).push('/observations/$_id/edit');
    await settle(tester);

    await tester.enterText(qa(CaptureKeys.notes), 'Modifié');
    await settle(tester);
    await tester.tap(qa(CaptureKeys.close));
    await settle(tester);
    expect(find.text('Abandonner les modifications ?'), findsOneWidget);

    await tester.tap(qa(CaptureKeys.draftKeep));
    await settle(tester);
    expect(qa(CaptureKeys.screen), findsOneWidget);
    expect(find.text('Modifié'), findsOneWidget);

    await tester.tap(qa(CaptureKeys.close));
    await settle(tester);
    await tester.tap(qa(CaptureKeys.draftDiscardConfirm));
    await settle(tester);
    expect(qa(CaptureKeys.screen), findsNothing);
    final row = await tester.runAsync(() => db.observationsDao.byId(_id));
    expect(row?.notes, isNot('Modifié'));
    await disposeApp(tester);
  });
}
