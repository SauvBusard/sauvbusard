import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/map/map_keys.dart';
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

bool _titleIs(WidgetTester tester, String title) =>
    find.descendant(of: qaKey(OnboardingKeys.title), matching: find.text(title)).evaluate().isNotEmpty;

bool _cardShown(WidgetTester tester) {
  final card = qaKey(OnboardingKeys.card);
  if (card.evaluate().isEmpty) return false;
  return tester.widget<AnimatedOpacity>(find.ancestor(of: card, matching: find.byType(AnimatedOpacity)).first).opacity == 1;
}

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
    app.controller.startChapter(Chapters.nest);
    final seen = <String>[];
    for (var i = 0; i < 10 && app.state.run != null; i++) {
      for (var f = 0; f < 60 && app.state.run != null && !(_cardShown(tester) && _titleIs(tester, app.state.run!.current.title())); f++) {
        await pumpFrames(tester, count: 1);
      }
      if (app.state.run == null) break;
      await pumpFrames(tester, count: 3);
      seen.add(app.state.run!.current.id);
      await tester.tap(qaKey(OnboardingKeys.next));
      await pumpFrames(tester, count: 2);
    }
    expect(app.state.run, isNull);
    expect(seen.first, 'create');
    expect(seen, isNot(contains('open')));
    expect(seen, isNot(contains('lifecycle')));
    expect(app.state.data.progress(Chapters.nest).status, ChapterStatus.done);
    await dispose(tester);
  });

  testWidgets('a chapter counts only the steps that apply to the account', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.account);
    await waitCard(tester);
    expect(app.state.run?.current.id, 'trash');
    expect(find.text('1 / 5'), findsOneWidget);
    expect(qaKey(OnboardingKeys.previous), findsNothing);
    await dispose(tester);
  });

  testWidgets('a card placed at the bottom stays above the navigation bar and the capture button', (tester) async {
    for (final mode in SbMode.values) {
      for (final (size, scale) in [(const Size(412, 892), 1.0), (const Size(360, 640), 1.0), (const Size(412, 892), 2.0)]) {
        final app = await pumpOnboarding(tester, db: db, mode: mode, size: size, scale: scale, data: _welcomed);
        for (final chapter in [Chapters.map, Chapters.nest, Chapters.sync]) {
          app.controller.startChapter(chapter, fromStart: true);
          await waitCard(tester);
          final card = _card(tester);
          final bar = tester.getRect(find.byType(SbNavBar));
          final fab = tester.getRect(qaKey(CaptureKeys.fab));
          final reason = '$chapter ${mode.name} $size x$scale';
          expect(card.bottom, lessThanOrEqualTo(bar.top), reason: reason);
          expect(card.bottom, lessThanOrEqualTo(fab.top), reason: reason);
          app.controller.stop();
          await pumpFrames(tester, count: 4);
        }
        await dispose(tester);
      }
    }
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
    final route = find.bySemanticsLabel(RegExp(r'^Visite guidée « La carte », étape 1 sur 7'));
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

  testWidgets('the map chapter walks through the filters panel and closes it', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.map);
    await waitCard(tester);
    expect(app.state.run?.current.id, 'layers_quick');
    await tester.tap(qaKey(OnboardingKeys.next));
    await waitCard(tester);
    expect(app.state.run?.current.id, 'legend_open');
    await tester.tap(qaKey(MapKeys.legendToggle));
    await waitCard(tester);
    expect(qaKey(MapKeys.legendPanel), findsOneWidget);
    expect(app.state.run?.current.id, 'glyphs');
    expect(qaKey(MapKeys.legendSymbols), findsOneWidget);
    expect(app.state.run?.skipped, isEmpty);
    await tester.tap(qaKey(OnboardingKeys.next));
    await waitCard(tester);
    expect(app.state.run?.current.id, 'period');
    await tester.tap(qaKey(OnboardingKeys.next));
    await waitCard(tester);
    expect(app.state.run?.current.id, 'details');
    await tester.tap(qaKey(OnboardingKeys.next));
    await waitCard(tester);
    expect(app.state.run?.current.id, 'legend_close');
    await tester.tap(qaKey(MapKeys.legendClose));
    await waitCard(tester);
    await pumpFrames(tester, count: 8);
    expect(qaKey(MapKeys.legendPanel), findsNothing);
    expect(app.state.run?.current.id, 'position');
    expect(tester.takeException(), isNull);
    await dispose(tester);
  });

  testWidgets('a tap outside the cut-out is absorbed', (tester) async {
    final app = await pumpOnboarding(tester, db: db, data: _welcomed);
    app.controller.startChapter(Chapters.map);
    await waitCard(tester);
    await tester.tap(qaKey(CaptureKeys.fab), warnIfMissed: false);
    await pumpFrames(tester, count: 4);
    expect(app.router.location, '/map');
    expect(app.state.run?.current.id, 'layers_quick');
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
    expect(qaKey(OnboardingKeys.welcomeStart), findsNothing);
    expect(qaKey(OnboardingKeys.welcomeLater), findsOneWidget);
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
