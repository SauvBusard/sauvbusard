import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/push/push_controller.dart';
import 'package:sauvbusard/core/push/push_platform.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../core/push/push_support.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'settings_support.dart' show tallScreen, tapQa;

String _text(WidgetTester tester, String key) => find
    .descendant(of: qa(key), matching: find.byType(Text))
    .evaluate()
    .map((e) => (e.widget as Text).data ?? '')
    .join(' ');

void main() {
  late AppDatabase db;
  late PushServer server;
  late FakePushPlatform push;

  setUp(() {
    db = memoryDatabase();
    server = PushServer();
    push = FakePushPlatform();
  });
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, {SessionState session = const SessionSignedIn(adminUser), bool platform = true}) async {
    await tallScreen(tester, height: 2400);
    await FeatureApp(
      db,
      server.handle,
      session: session,
      extra: [pushPlatformProvider.overrideWithValue(platform ? push : null)],
    ).open(tester, '/settings');
  }

  appTest('the row is hidden for a non-admin', (tester) async {
    await open(tester, session: const SessionSignedIn(testUser));
    expect(qa(SettingsKeys.push), findsNothing);
  });

  appTest('the row is hidden where push is unsupported', (tester) async {
    await open(tester, platform: false);
    expect(qa(SettingsKeys.security), findsOneWidget);
    expect(qa(SettingsKeys.push), findsNothing);
  });

  appTest('toggling on then off', (tester) async {
    await open(tester);
    expect(_text(tester, SettingsKeys.pushStatus), 'Désactivées');

    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    expect(_text(tester, SettingsKeys.pushStatus), startsWith('Activées'));
    expect(server.devices, hasLength(1));
    expect(qa(SettingsKeys.pushRetry), findsNothing);

    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    expect(_text(tester, SettingsKeys.pushStatus), 'Désactivées');
    expect(server.devices, isEmpty);
  });

  appTest('permission denied links to the system settings', (tester) async {
    push.grant = PushPermission.denied;
    await open(tester);
    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);

    expect(_text(tester, SettingsKeys.pushStatus), contains('refusées'));
    expect(qa(SettingsKeys.pushRetry), findsNothing);
    await tapQa(tester, SettingsKeys.pushOpenSettings);
    expect(push.settingsOpened, 1);
  });

  appTest('a build without push explains it and the switch stays off', (tester) async {
    push.isAvailable = false;
    await open(tester);
    expect(_text(tester, SettingsKeys.pushStatus), 'Notifications indisponibles dans cette version de l\'app.');

    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    expect(_text(tester, SettingsKeys.pushStatus), contains('indisponibles'));
    expect(qa(SettingsKeys.pushRetry), findsNothing);
    expect(server.devices, isEmpty);
  });

  appTest('a server error offers a retry', (tester) async {
    server.failPost = (status: 503, code: 'internal');
    await open(tester);
    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    expect(_text(tester, SettingsKeys.pushStatus), contains('serveur'));

    server.failPost = null;
    await tapQa(tester, SettingsKeys.pushRetry);
    await settle(tester);
    expect(_text(tester, SettingsKeys.pushStatus), startsWith('Activées'));
  });
}

void appTest(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await disposeApp(tester);
  });
}
