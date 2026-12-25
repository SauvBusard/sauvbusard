import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/push/push_controller.dart';
import 'package:sauvbusard/core/push/push_platform.dart';
import 'package:sauvbusard/features/notifications/notifications_keys.dart';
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

  appTest('the section is shown to an observer, without the registrations kind', (tester) async {
    server.admin = false;
    await open(tester, session: const SessionSignedIn(testUser));
    expect(qa(NotificationsKeys.section), findsOneWidget);
    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    expect(qa(NotificationsKeys.kindMessages), findsOneWidget);
    expect(qa(NotificationsKeys.kindRegistrations), findsNothing);
  });

  appTest('the section is hidden for a pending account', (tester) async {
    server.me = pendingMember;
    await open(tester, session: SessionSignedIn(pendingMember));
    expect(qa(NotificationsKeys.section), findsNothing);
  });

  appTest('where push is unsupported only the received messages remain', (tester) async {
    await open(tester, platform: false);
    expect(qa(SettingsKeys.security), findsOneWidget);
    expect(qa(SettingsKeys.push), findsNothing);
    expect(qa(NotificationsKeys.received), findsOneWidget);
  });

  appTest('kinds appear when enabled and each switch is saved', (tester) async {
    await open(tester);
    expect(qa(NotificationsKeys.kindMessages), findsNothing);
    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    expect(qa(NotificationsKeys.kindRegistrations), findsOneWidget);
    expect(qa(NotificationsKeys.kindMessages), findsOneWidget);

    await tapQa(tester, NotificationsKeys.kindRegistrations);
    await settle(tester);
    expect(server.prefs['registrations'], isFalse);
    expect(server.prefs['messages'], isTrue);
    expect(qa(NotificationsKeys.kindsError), findsNothing);
  });

  appTest('a failed preference read or save shows an error', (tester) async {
    server.failPrefs = true;
    await open(tester);
    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    expect(qa(NotificationsKeys.kindsError), findsOneWidget);
    expect(qa(NotificationsKeys.kindMessages), findsNothing);
  });

  appTest('the test button reports the outcome', (tester) async {
    await open(tester);
    expect(qa(NotificationsKeys.test), findsNothing);
    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);

    await tapQa(tester, NotificationsKeys.test);
    await settle(tester);
    expect(_text(tester, NotificationsKeys.testResult), startsWith('Notification envoyée'));

    server
      ..testOutcome = 'disabled'
      ..testReason = 'service_disabled';
    await tapQa(tester, NotificationsKeys.test);
    await settle(tester);
    expect(_text(tester, NotificationsKeys.testResult), contains('pas configuré'));

    server
      ..testOutcome = 'failed'
      ..testReason = 'unreachable';
    await tapQa(tester, NotificationsKeys.test);
    await settle(tester);
    expect(_text(tester, NotificationsKeys.testResult), contains('unreachable'));

    server.testRateLimited = true;
    await tapQa(tester, NotificationsKeys.test);
    await settle(tester);
    expect(_text(tester, NotificationsKeys.testResult), contains('30 secondes'));
  });

  appTest('a gone device is reported and offers a retry', (tester) async {
    await open(tester);
    await tapQa(tester, SettingsKeys.pushToggle);
    await settle(tester);
    server.testOutcome = 'gone';
    await tapQa(tester, NotificationsKeys.test);
    await settle(tester);
    expect(_text(tester, NotificationsKeys.testResult), contains('Réessayer'));
    expect(qa(SettingsKeys.pushRetry), findsOneWidget);
    expect(qa(NotificationsKeys.test), findsNothing);

    server.testOutcome = 'delivered';
    await tapQa(tester, SettingsKeys.pushRetry);
    await settle(tester);
    expect(_text(tester, SettingsKeys.pushStatus), startsWith('Activées'));
  });

  appTest('received messages open from the settings', (tester) async {
    server.inbox.add({
      'id': '018f0000-0000-7000-8000-00000000aa01',
      'title': 'Réunion de printemps',
      'body': 'Rendez-vous samedi à la maison de la nature.',
      'created_at': '2026-12-24T09:00:00Z',
    });
    await open(tester);
    await tapQa(tester, NotificationsKeys.received);
    await settle(tester);
    expect(qa(NotificationsKeys.messagesScreen), findsOneWidget);
    await tapQa(tester, NotificationsKeys.messageRow('018f0000-0000-7000-8000-00000000aa01'));
    await settle(tester);
    expect(_text(tester, NotificationsKeys.messageTitle), 'Réunion de printemps');
    expect(_text(tester, NotificationsKeys.messageBody), startsWith('Rendez-vous samedi'));
  });

  appTest('no received message shows the empty state', (tester) async {
    await open(tester);
    await tapQa(tester, NotificationsKeys.received);
    await settle(tester);
    expect(qa(NotificationsKeys.messagesEmpty), findsOneWidget);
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
