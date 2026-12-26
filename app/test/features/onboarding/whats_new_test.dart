import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/onboarding/onboarding_keys.dart';
import 'package:sauvbusard/features/onboarding/tutorial_chapters.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';
import 'package:sauvbusard/features/onboarding/whats_new_keys.dart';

import '../../support/test_app.dart';
import 'onboarding_support.dart';

const _welcomed = TutorialData(
  version: tutorialVersion,
  welcome: {WelcomeKind.full, WelcomeKind.pending},
);

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('the window opens after an update, lists the changes and closes', (tester) async {
    final app = await pumpOnboarding(
      tester,
      db: db,
      data: _welcomed.newsAcknowledged('0.2.6'),
      appVersion: '0.2.7',
    );
    await pumpFrames(tester, count: 12);
    expect(qaKey(WhatsNewKeys.sheet), findsOneWidget);
    expect(find.text('Nouveautés de la version 0.2.7'), findsOneWidget);
    expect(find.textContaining('Onglet'), findsNothing);
    expect(qaKey(WhatsNewKeys.discover), findsOneWidget);
    await tester.tap(qaKey(WhatsNewKeys.close));
    await pumpFrames(tester, count: 10);
    expect(qaKey(WhatsNewKeys.sheet), findsNothing);
    expect(app.state.news, isNull);
    expect(app.state.run, isNull);
    expect(app.state.data.newsSeen, '0.2.7');
    await dispose(tester);
  });

  testWidgets('Découvrir starts the tour of the new steps only', (tester) async {
    final app = await pumpOnboarding(
      tester,
      db: db,
      data: _welcomed.newsAcknowledged('0.2.6'),
      appVersion: '0.2.7',
    );
    await pumpFrames(tester, count: 12);
    await tester.tap(qaKey(WhatsNewKeys.discover));
    await pumpFrames(tester, count: 10);
    await waitCard(tester);
    expect(qaKey(WhatsNewKeys.sheet), findsNothing);
    final run = app.state.run!;
    expect(run.chapter, Chapters.map);
    expect(run.news, {'0.2.7'});
    expect(run.current.id, 'layers_quick');
    expect(find.text('1 / 4'), findsOneWidget);
    await dispose(tester);
  });

  testWidgets('no window when the version did not change', (tester) async {
    await pumpOnboarding(
      tester,
      db: db,
      data: _welcomed.newsAcknowledged('0.2.7'),
      appVersion: '0.2.7',
    );
    await pumpFrames(tester, count: 12);
    expect(qaKey(WhatsNewKeys.sheet), findsNothing);
    await dispose(tester);
  });

  testWidgets('a fresh install gets the welcome, not the window', (tester) async {
    await pumpOnboarding(tester, db: db, appVersion: '0.2.7');
    await pumpFrames(tester, count: 12);
    expect(qaKey(OnboardingKeys.welcome), findsOneWidget);
    expect(qaKey(WhatsNewKeys.sheet), findsNothing);
    await dispose(tester);
  });

  testWidgets('no window when the prompts are disabled', (tester) async {
    await pumpOnboarding(
      tester,
      db: db,
      prompts: false,
      data: _welcomed.newsAcknowledged('0.2.6'),
      appVersion: '0.2.7',
    );
    await pumpFrames(tester, count: 12);
    expect(qaKey(WhatsNewKeys.sheet), findsNothing);
    await dispose(tester);
  });

  testWidgets('Réglages › Aide › Nouveautés opens it again, even in a dev build', (tester) async {
    await pumpOnboarding(
      tester,
      db: db,
      data: _welcomed.newsAcknowledged('0.2.7'),
      location: '/settings',
    );
    await pumpFrames(tester, count: 6);
    await tester.ensureVisible(qaKey(WhatsNewKeys.settingsEntry));
    await tester.tap(qaKey(WhatsNewKeys.settingsEntry));
    await pumpFrames(tester, count: 10);
    expect(qaKey(WhatsNewKeys.sheet), findsOneWidget);
    expect(find.text('Nouveautés de la version 0.2.7'), findsOneWidget);
    await dispose(tester);
  });
}
