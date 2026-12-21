import 'package:material_ui/material_ui.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../support/feature_app.dart';
import '../support/test_app.dart';

const _someone = '018f3333-0000-7000-8000-000000000001';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  test('chrome classification', () {
    expect(chromeFor('/map'), ShellChrome.tab);
    expect(chromeFor('/mine'), ShellChrome.tab);
    expect(chromeFor('/nests'), ShellChrome.tab);
    expect(chromeFor('/stats'), ShellChrome.tab);
    expect(chromeFor('/observations/abc'), ShellChrome.detail);
    expect(chromeFor('/users/abc'), ShellChrome.detail);
    expect(chromeFor('/nests/abc'), ShellChrome.detail);
    expect(chromeFor('/settings'), ShellChrome.detail);
    expect(chromeFor('/settings/security'), ShellChrome.detail);
    expect(chromeFor('/about'), ShellChrome.detail);
    expect(chromeFor('/join/abc'), ShellChrome.detail);
    expect(chromeFor('/nests/new'), ShellChrome.fullscreen);
    expect(chromeFor('/nests/abc/edit'), ShellChrome.fullscreen);
    expect(chromeFor('/nests/abc/visits/new'), ShellChrome.fullscreen);
    expect(chromeFor('/nests/abc/chicks/x/edit'), ShellChrome.fullscreen);
    expect(chromeFor('/observations/abc/edit'), ShellChrome.fullscreen);
  });

  for (final path in [
    '/users/$_someone',
    '/observations/$_someone',
    '/settings',
    '/settings/security',
    '/about',
    '/join/$_someone',
  ]) {
    testWidgets('$path shows one bar, the bottom bar and the sync chip', (tester) async {
      tester.view.physicalSize = const Size(420, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final app = FeatureApp(db, (options) async => (status: 404, body: <String, Object?>{}));
      await app.open(tester, path);

      expect(find.byType(SbAppBar), findsOneWidget);
      expect(qa(CaptureKeys.fab), findsOneWidget);
      expect(qa('shell.sync_now'), findsOneWidget);
      expect(qa(ShellKeys.navSettings), findsNothing);
      await disposeApp(tester);
    });
  }

  testWidgets('tabs keep the shell bar with the sync chip and the avatar', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(db, (options) async => (status: 200, body: <String, Object?>{}));
    await app.open(tester, '/mine');

    expect(find.byType(SbAppBar), findsOneWidget);
    expect(qa('shell.sync_now'), findsOneWidget);
    expect(qa(ShellKeys.navSettings), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('Moi opens from the avatar and goes back to the tab it came from', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(db, (options) async => (status: 200, body: <String, Object?>{}));
    await app.open(tester, '/stats');

    await tester.tap(qa(ShellKeys.navSettings));
    await settle(tester);
    expect(qa(SettingsKeys.logout), findsOneWidget);
    expect(find.byType(SbAppBar), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await settle(tester);
    final router = app.container(tester).read(routerProvider);
    expect(router.state.uri.path, '/stats');
    await disposeApp(tester);
  });

  testWidgets('forms of a nest hide the bottom bar', (tester) async {
    tester.view.physicalSize = const Size(420, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = FeatureApp(db, (options) async => (status: 200, body: <String, Object?>{}));
    await app.open(tester, '/nests/new');

    expect(qa(CaptureKeys.fab), findsNothing);
    await disposeApp(tester);
  });
}
