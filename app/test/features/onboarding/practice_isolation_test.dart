import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/features/capture/capture_controller.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart';
import 'package:sauvbusard/features/onboarding/onboarding_keys.dart';
import 'package:sauvbusard/features/onboarding/tutorial_chapters.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';

import '../../support/test_app.dart';
import 'onboarding_support.dart';

const _welcomed = TutorialData(version: tutorialVersion, welcome: {WelcomeKind.full});

Uint8List _jpeg() {
  final image = img.Image(width: 64, height: 64);
  for (final p in image) {
    p
      ..r = 120
      ..g = 140 + p.x
      ..b = 90;
  }
  return img.encodeJpg(image, quality: 80);
}

Future<Map<String, int>> _counts(AppDatabase db) async => {
  'observations': (await db.select(db.observations).get()).length,
  'photos': (await db.select(db.photosLocal).get()).length,
  'videos': (await db.select(db.videosLocal).get()).length,
  'outbox': (await db.select(db.outbox).get()).length,
};

const _empty = {'observations': 0, 'photos': 0, 'videos': 0, 'outbox': 0};

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('practice capture never reaches the outbox, the map, the list or the media queue', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.capture);
    await waitCard(tester);

    await tester.tap(qaKey(CaptureKeys.fab));
    await waitCard(tester);
    expect(app.router.location, '/capture');
    expect(qaKey(OnboardingKeys.practiceBanner), findsOneWidget);
    expect(app.state.run?.current.id, 'practice');
    expect(app.container.read(practiceCaptureProvider), isTrue);

    final form = app.container.read(captureFormProvider(null).notifier);
    await tester.runAsync(
      () => form.addPhoto(EncodedPhoto(bytes: _jpeg(), thumb: _jpeg(), width: 64, height: 64)),
    );
    form.setSpecies('pygargus');
    form.setBreeding(5);
    await pumpFrames(tester, count: 2);

    while (app.state.run?.current.id != 'save') {
      await tester.tap(qaKey(OnboardingKeys.next));
      await waitCard(tester);
    }
    await tester.tap(qaKey(CaptureKeys.save));
    await waitCard(tester);
    expect(app.state.run?.current.id, 'after');
    expect(app.router.location, '/map');

    await tester.tap(qaKey(OnboardingKeys.next));
    await pumpFrames(tester, count: 6);
    expect(app.state.run, isNull);
    expect(app.state.data.progress(Chapters.capture).status, ChapterStatus.done);
    expect(app.state.data.tasks, contains(FirstStepTask.practice));
    expect(app.state.data.tasks, isNot(contains(FirstStepTask.observation)));

    expect(await tester.runAsync(() => _counts(db)), _empty);
    final live = await tester.runAsync(() => db.observationsDao.live());
    expect(live, isEmpty);
    expect(await tester.runAsync(() => db.kvDao.pref(practicePref)), isNull);
    expect(await tester.runAsync(() => db.kvDao.pref('last_species')), isNull);
    expect(app.container.read(practiceCaptureProvider), isFalse);
    await dispose(tester);
  });

  testWidgets('leaving the tour mid-capture closes the practice screen and keeps nothing', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.capture);
    await waitCard(tester);
    await tester.tap(qaKey(CaptureKeys.fab));
    await waitCard(tester);
    expect(await tester.runAsync(() => db.kvDao.pref(practicePref)), isNotNull);

    await tester.tap(qaKey(OnboardingKeys.skip));
    await pumpFrames(tester, count: 8);
    expect(app.state.run, isNull);
    expect(app.router.location, '/map');
    expect(app.state.data.progress(Chapters.capture).status, ChapterStatus.inProgress);
    expect(await tester.runAsync(() => _counts(db)), _empty);
    expect(await tester.runAsync(() => db.kvDao.pref(practicePref)), isNull);
    await dispose(tester);
  });

  test('the capture controller refuses to save while practice is running', () async {
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(db),
      ],
    );
    addTearDown(container.dispose);
    container.listen(onboardingProvider, (_, _) {});
    container.listen(captureFormProvider(null), (_, _) {});
    for (var i = 0; i < 50 && !container.read(onboardingProvider).loaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    container.read(onboardingProvider.notifier).startChapter(Chapters.capture);
    final form = container.read(captureFormProvider(null).notifier);
    form.setMapPoint(48.7, 5.9);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(await form.save(), isNull);
    expect(await _counts(db), _empty);

    container.read(onboardingProvider.notifier).stop();
    expect(await form.save(), isNotNull);
    expect((await _counts(db))['outbox'], 1);
  });

  test('leftovers of a practice interrupted by a kill are purged at next start', () async {
    const id = '018f9999-0000-7000-8000-000000000001';
    final now = DateTime.utc(2026, 6, 15, 8);
    await db.kvDao.setPref(practicePref, id);
    await db.observationsDao.saveLocal(
      ObservationsCompanion.insert(
        id: id,
        createdAt: now,
        updatedAt: now,
        observedAt: now,
        lat: 48.7,
        lon: 5.9,
        locationSource: 'gps',
        species: 'pygargus',
        sex: 'male',
        breedingIndex: 1,
        tagStatus: 'undefined',
        melanistic: false,
        count: 1,
        notes: '',
        authorId: Value(testUser.id),
      ),
      newPhotos: [
        PhotosLocalCompanion.insert(
          id: '018f9999-0000-7000-8000-000000000002',
          observationId: const Value(id),
          data: Value(_jpeg()),
          createdAt: now,
        ),
      ],
      now: now,
    );
    expect((await _counts(db))['outbox'], 1);

    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sessionProvider.overrideWith(() => FakeSession(const SessionSignedIn(testUser))),
        syncAutoStartProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    container.listen(onboardingProvider, (_, _) {});
    for (var i = 0; i < 50 && !container.read(onboardingProvider).loaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(await _counts(db), _empty);
    expect(await db.outboxDao.pending(), isEmpty);
    expect(await db.kvDao.pref(practicePref), isNull);
    expect(OutboxEntity.observation.wire, 'observation');
  });
}
