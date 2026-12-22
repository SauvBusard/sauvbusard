import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/onboarding/onboarding_keys.dart';
import 'package:sauvbusard/features/onboarding/spotlight.dart';
import 'package:sauvbusard/features/onboarding/tutorial_chapters.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../support/test_app.dart';
import 'onboarding_support.dart';

const _welcomed = TutorialData(version: tutorialVersion, welcome: {WelcomeKind.full, WelcomeKind.pending});

SpotlightPainter _painter(WidgetTester tester) => tester
    .widgetList<CustomPaint>(find.byType(CustomPaint))
    .map((p) => p.painter)
    .whereType<SpotlightPainter>()
    .single;

Rect _card(WidgetTester tester) => tester.getRect(qaKey(OnboardingKeys.card));

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('the cut-out wraps the target with its own rounded shape and the card never covers it', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.capture);
    await waitCard(tester);
    final fab = tester.getRect(qaKey(CaptureKeys.fab));
    final hole = _painter(tester).to!;
    expect(hole.rect.contains(fab.topLeft) && hole.rect.contains(fab.bottomRight), isTrue);
    expect(hole.rect.width - fab.width, lessThanOrEqualTo(16));
    expect(hole.radius, closeTo(hole.rect.shortestSide / 2, 0.5));
    expect(_card(tester).overlaps(hole.rect), isFalse);
    await dispose(tester);
  });

  testWidgets('a target below the fold is scrolled into view before it is shown', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed, size: const Size(360, 640));
    app.controller.startChapter(Chapters.account);
    await waitCard(tester);
    expect(app.state.run?.current.id, 'trash');
    final trash = tester.getRect(qaKey(SettingsKeys.trash));
    expect(trash.top, greaterThanOrEqualTo(0));
    expect(trash.bottom, lessThanOrEqualTo(640));
    expect(_painter(tester).to!.rect.overlaps(trash), isTrue);
    expect(_card(tester).overlaps(trash), isFalse);
    await dispose(tester);
  });

  testWidgets('a missing target is skipped instead of blocking the tour', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.account);
    expect(app.state.run?.current.id, 'card');
    await waitCard(tester);
    expect(app.state.run?.current.id, 'trash');
    expect(find.text('2 / 6'), findsOneWidget);
    expect(qaKey(OnboardingKeys.previous), findsNothing);
    await dispose(tester);
  });

  testWidgets('a small phone at 200 % text fits the card without overflow', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed, size: const Size(360, 640), scale: 2);
    for (final chapter in [Chapters.capture, Chapters.map, Chapters.sync]) {
      app.controller.startChapter(chapter);
      await waitCard(tester);
      expect(tester.takeException(), isNull, reason: chapter);
      final card = _card(tester);
      expect(card.left, greaterThanOrEqualTo(0));
      expect(card.right, lessThanOrEqualTo(360));
      expect(card.top, greaterThanOrEqualTo(0));
      expect(card.bottom, lessThanOrEqualTo(640));
      final next = tester.getRect(qaKey(OnboardingKeys.next));
      expect(card.contains(next.center), isTrue);
      app.controller.stop();
      await pumpFrames(tester, count: 4);
    }
    await dispose(tester);
  });

  testWidgets('the coach mark is announced as a route with its full label and does not trap focus', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.map);
    await waitCard(tester);
    final route = find.bySemanticsLabel(RegExp(r'^Visite guidée « La carte », étape 1 sur 6'));
    expect(route, findsOneWidget);
    final data = tester.getSemantics(route).getSemanticsData();
    expect(data.flagsCollection.scopesRoute, isTrue);
    expect(data.flagsCollection.namesRoute, isTrue);
    expect(data.label, contains('La carte'));
    expect(data.label, contains('1'));
    expect(
      tester.getSemantics(qaKey(OnboardingKeys.next)).getSemanticsData().hasAction(SemanticsAction.tap),
      isTrue,
    );
    expect(find.bySemanticsIdentifier('shell.sync_now'), findsOneWidget);
    semantics.dispose();
    await dispose(tester);
  });

  testWidgets('tapping the highlighted control performs it and advances', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.capture);
    await waitCard(tester);
    await tester.tap(qaKey(CaptureKeys.fab));
    await waitCard(tester);
    expect(app.router.location, '/capture');
    expect(app.state.run?.current.id, 'practice');
    app.controller.stop();
    await pumpFrames(tester, count: 8);
    expect(app.router.location, '/map');
    await dispose(tester);
  });

  testWidgets('a tap outside the cut-out is absorbed', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.map);
    await waitCard(tester);
    await tester.tap(qaKey(CaptureKeys.fab), warnIfMissed: false);
    await pumpFrames(tester, count: 4);
    expect(app.router.location, '/map');
    expect(app.state.run?.current.id, 'period');
    await dispose(tester);
  });

  testWidgets('back closes the tour', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.map);
    await waitCard(tester);
    await tester.binding.handlePopRoute();
    await pumpFrames(tester, count: 4);
    expect(app.state.run, isNull);
    expect(qaKey(OnboardingKeys.overlay), findsNothing);
    await dispose(tester);
  });

  testWidgets('the welcome appears once, later keeps it closed, the checklist shows on home', (tester) async {
    final app = await pumpOnboarding(tester, db: db);
    await pumpFrames(tester, count: 4);
    expect(qaKey(OnboardingKeys.welcome), findsOneWidget);
    await tester.tap(qaKey(OnboardingKeys.welcomeLater));
    await pumpFrames(tester, count: 6);
    expect(qaKey(OnboardingKeys.welcome), findsNothing);
    expect(qaKey(OnboardingKeys.firstSteps), findsOneWidget);
    expect(app.state.data.welcome, contains(WelcomeKind.full));
    await tester.tap(qaKey(OnboardingKeys.firstStepsDismiss));
    await pumpFrames(tester, count: 4);
    expect(qaKey(OnboardingKeys.firstSteps), findsNothing);
    await dispose(tester);
  });

  testWidgets('tutorial screen replays a chapter and resets tips', (tester) async {
    final app = await pumpOnboarding(
      tester,
      db: db,
      data: _welcomed.completed(Chapters.map),
      location: '/settings/tutorial',
    );
    expect(qaKey(OnboardingKeys.chapterState(Chapters.map)), findsOneWidget);
    await tester.tap(qaKey(OnboardingKeys.chapterPlay(Chapters.map)));
    await waitCard(tester);
    expect(app.state.run?.chapter, Chapters.map);
    expect(app.router.location, '/map');
    await tester.tap(qaKey(OnboardingKeys.skip));
    await pumpFrames(tester, count: 4);
    app.router.go('/settings/tutorial');
    await pumpFrames(tester, count: 6);
    await tester.ensureVisible(qaKey(OnboardingKeys.reset));
    await tester.tap(qaKey(OnboardingKeys.reset));
    await pumpFrames(tester, count: 6);
    await tester.tap(qaKey(OnboardingKeys.resetConfirm));
    await pumpFrames(tester, count: 6);
    expect(app.state.data.chapters, isEmpty);
    expect(app.state.data.welcome, isEmpty);
    await dispose(tester);
  });

  testWidgets('a pending account sees the reduced welcome on its waiting screen', (tester) async {
    await pumpOnboarding(tester, db: db, user: pendingUser);
    await pumpFrames(tester, count: 4);
    expect(qaKey(OnboardingKeys.welcome), findsOneWidget);
    expect(find.textContaining('réservées aux membres validés'), findsOneWidget);
    expect(qaKey(OnboardingKeys.firstSteps), findsNothing);
    await dispose(tester);
  });

  testWidgets('the help button starts the chapter of the current tab', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    await tester.tap(qaKey(OnboardingKeys.help));
    await waitCard(tester);
    expect(app.state.run?.chapter, Chapters.map);
    await dispose(tester);
  });

  testWidgets('prompts disabled: no welcome and no checklist', (tester) async {
    await pumpOnboarding(tester, db: db, prompts: false);
    await pumpFrames(tester, count: 4);
    expect(qaKey(OnboardingKeys.welcome), findsNothing);
    expect(qaKey(OnboardingKeys.firstSteps), findsNothing);
    await dispose(tester);
  });

  test('chapter ids are unique and every step has text', () {
    final ids = tutorialChapters.map((c) => c.id).toSet();
    expect(ids.length, tutorialChapters.length);
    for (final c in tutorialChapters) {
      expect(c.steps, isNotEmpty);
      for (final s in c.steps) {
        expect(s.title().trim(), isNotEmpty);
        expect(s.body().trim(), isNotEmpty);
        expect(s.targets, isNotEmpty);
      }
    }
    expect(testUser.isPending, isFalse);
  });
}
