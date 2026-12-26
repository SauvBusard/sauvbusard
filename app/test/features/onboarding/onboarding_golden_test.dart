import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/onboarding/onboarding_host.dart';
import 'package:sauvbusard/features/onboarding/onboarding_keys.dart';
import 'package:sauvbusard/features/onboarding/tutorial_chapters.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';
import 'package:sauvbusard/features/onboarding/whats_new_keys.dart';

import '../../support/test_app.dart';
import 'onboarding_support.dart';

const _welcomed = TutorialData(version: tutorialVersion, welcome: {WelcomeKind.full, WelcomeKind.pending});

Future<void> _shot(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull);
  await expectLater(find.byType(OnboardingHost), matchesGoldenFile('goldens/$name.png'));
}

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());
  final skip = !Platform.isLinux;

  for (final mode in SbMode.values) {
    final m = mode.name;

    testWidgets('golden welcome full $m', (tester) async {
      await pumpOnboarding(tester, db: db, mode: mode);
      await pumpFrames(tester, count: 6);
      expect(qaKey(OnboardingKeys.welcome), findsOneWidget);
      await _shot(tester, 'welcome_full_$m');
      await dispose(tester);
    }, skip: skip);

    testWidgets('golden welcome pending $m', (tester) async {
      await pumpOnboarding(tester, db: db, mode: mode, user: pendingUser);
      await pumpFrames(tester, count: 6);
      expect(qaKey(OnboardingKeys.welcome), findsOneWidget);
      await _shot(tester, 'welcome_pending_$m');
      await dispose(tester);
    }, skip: skip);

    for (final chapter in tutorialChapters) {
      testWidgets('golden chapter ${chapter.id} first step $m', (tester) async {
        final Me user = chapter.id == Chapters.admin ? adminUser : testUser;
        final app = await pumpOnboarding(tester, db: db, mode: mode, user: user, data: _welcomed);
        app.controller.startChapter(chapter.id);
        await waitCard(tester);
        await _shot(tester, 'chapter_${chapter.id}_$m');
        await dispose(tester);
      }, skip: skip);
    }

    testWidgets('golden whats new $m', (tester) async {
      await pumpOnboarding(
        tester,
        db: db,
        mode: mode,
        data: _welcomed.newsAcknowledged('0.2.6'),
        appVersion: '0.2.7',
      );
      await pumpFrames(tester, count: 12);
      expect(qaKey(WhatsNewKeys.sheet), findsOneWidget);
      await _shot(tester, 'whats_new_$m');
      await dispose(tester);
    }, skip: skip);

    testWidgets('golden tutorial screen $m', (tester) async {
      final data = _welcomed
          .completed(Chapters.capture)
          .reached(Chapters.map, 2);
      await pumpOnboarding(tester, db: db, mode: mode, data: data, location: '/settings/tutorial');
      await _shot(tester, 'tutorial_screen_$m');
      await dispose(tester);
    }, skip: skip);

    testWidgets('golden first steps $m', (tester) async {
      final data = _welcomed.ticked(FirstStepTask.practice).ticked(FirstStepTask.legend);
      await pumpOnboarding(tester, db: db, mode: mode, data: data);
      expect(qaKey(OnboardingKeys.firstSteps), findsOneWidget);
      await tester.tap(qaKey(OnboardingKeys.firstSteps));
      await pumpFrames(tester, count: 8);
      await _shot(tester, 'first_steps_$m');
      await dispose(tester);
    }, skip: skip);
  }

  testWidgets('golden small phone 200 % capture step', (tester) async {
    final app = await pumpOnboarding(
      tester,
      db: db,
      size: const Size(360, 640),
      scale: 2,
      data: _welcomed,
    );
    app.controller.startChapter(Chapters.capture);
    await waitCard(tester);
    await _shot(tester, 'small_x2_capture');
    await dispose(tester);
  }, skip: skip);

  testWidgets('golden small phone bottom-placed card', (tester) async {
    final app = await pumpOnboarding(tester, db: db, size: const Size(360, 640), data: _welcomed);
    app.controller.startChapter(Chapters.sync);
    await waitCard(tester);
    await _shot(tester, 'small_bottom_sync');
    await dispose(tester);
  }, skip: skip);

  testWidgets('golden small phone 200 % welcome', (tester) async {
    await pumpOnboarding(tester, db: db, size: const Size(360, 640), scale: 2);
    await pumpFrames(tester, count: 6);
    await _shot(tester, 'small_x2_welcome');
    await dispose(tester);
  }, skip: skip);

  testWidgets('golden tablet landscape map step', (tester) async {
    final app = await pumpOnboarding(
      tester,
      db: db,
      size: const Size(1024, 768),
      data: _welcomed,
    );
    app.controller.startChapter(Chapters.map);
    await waitCard(tester);
    await _shot(tester, 'tablet_map');
    await dispose(tester);
  }, skip: skip);
}
