import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/device/external_navigator.dart';
import 'package:sauvbusard/core/push/push_controller.dart';
import 'package:sauvbusard/core/push/push_platform.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'push_support.dart';

const _pending = '/admin/accounts?status=pending';

void main() {
  late AppDatabase db;
  late PushServer server;
  late FakePushPlatform push;

  setUp(() {
    db = memoryDatabase();
    server = PushServer();
    push = FakePushPlatform(token: 'fcm-token-aaa');
  });
  tearDown(() => db.close());

  Future<FeatureApp> boot(WidgetTester tester, {SessionState? session, FakePushPlatform? platform}) async {
    final app = FeatureApp(
      db,
      server.handle,
      session: session ?? const SessionSignedIn(adminUser),
      extra: [pushPlatformProvider.overrideWithValue(platform ?? push)],
    );
    await app.open(tester, '/settings');
    return app;
  }

  PushController controllerOf(WidgetTester tester, FeatureApp app) =>
      app.container(tester).read(pushControllerProvider.notifier);

  PushState stateOf(WidgetTester tester, FeatureApp app) =>
      app.container(tester).read(pushControllerProvider);

  Future<void> run(WidgetTester tester, Future<void> Function() body) async {
    await tester.runAsync(body);
    await settle(tester);
  }

  Future<String?> pref(WidgetTester tester, FeatureApp app, String key) =>
      tester.runAsync(() => app.container(tester).read(kvDaoProvider).pref(key)).then((v) => v);

  appTest('enabling asks permission, registers and posts the endpoint', (tester) async {
    final app = await boot(tester);
    expect(stateOf(tester, app).available, isTrue);
    expect(stateOf(tester, app).status, PushStatus.off);

    await run(tester, controllerOf(tester, app).enable);

    expect(push.permissionRequests, 1);
    expect(push.registerCalls, 1);
    expect(server.devices.values.single, {
      'platform': 'fcm',
      'token': 'fcm-token-aaa',
    });
    expect(stateOf(tester, app).status, PushStatus.active);
    expect(stateOf(tester, app).enabled, isTrue);
    expect(await pref(tester, app, 'push.device.${adminUser.id}'), 'dev-0');
  });

  appTest('APNs platform sends its kind', (tester) async {
    final apns = FakePushPlatform(kind: 'apns', token: 'ab' * 32);
    final app = await boot(tester, platform: apns);
    await run(tester, controllerOf(tester, app).enable);
    expect(server.devices.values.single, {'platform': 'apns', 'token': 'ab' * 32});
  });

  appTest('permission denied registers nothing', (tester) async {
    push.grant = PushPermission.denied;
    final app = await boot(tester);
    await run(tester, controllerOf(tester, app).enable);

    expect(stateOf(tester, app).status, PushStatus.permissionDenied);
    expect(push.registerCalls, 0);
    expect(server.log.where((l) => l.contains('push-devices')), isEmpty);
  });

  appTest('a build without push says so and stays off', (tester) async {
    push.isAvailable = false;
    final app = await boot(tester);
    expect(stateOf(tester, app).available, isTrue);
    expect(stateOf(tester, app).status, PushStatus.unavailable);

    await run(tester, controllerOf(tester, app).enable);
    expect(stateOf(tester, app).status, PushStatus.unavailable);
    expect(stateOf(tester, app).enabled, isFalse);
    expect(push.permissionRequests, 0);
    expect(push.registerCalls, 0);
    expect(await pref(tester, app, 'push.enabled.${adminUser.id}'), isNull);

    push.isAvailable = true;
    await run(tester, controllerOf(tester, app).enable);
    expect(stateOf(tester, app).status, PushStatus.active);
    expect(server.devices, hasLength(1));
  });

  appTest('an enabled admin on a build without push is shown unavailable at start', (tester) async {
    await tester.runAsync(() => db.kvDao.setPref('push.enabled.${adminUser.id}', 'true'));
    push.isAvailable = false;
    final app = await boot(tester);
    expect(stateOf(tester, app).status, PushStatus.unavailable);
    expect(push.registerCalls, 0);
  });

  appTest('a new token replaces the previous device', (tester) async {
    final app = await boot(tester);
    await run(tester, controllerOf(tester, app).enable);
    expect(server.devices.keys, ['dev-0']);

    push.rotateToken('fcm-token-bbb');
    await settle(tester);

    expect(server.log, containsAllInOrder(['DELETE /me/push-devices/dev-0', 'POST /me/push-devices']));
    expect(server.devices.keys, ['dev-1']);
    expect(server.devices['dev-1']!['token'], 'fcm-token-bbb');
    expect(stateOf(tester, app).status, PushStatus.active);
  });

  appTest('disabling deletes the device and unregisters', (tester) async {
    final app = await boot(tester);
    await run(tester, controllerOf(tester, app).enable);
    await run(tester, controllerOf(tester, app).disable);

    expect(server.devices, isEmpty);
    expect(push.unregisterCalls, 1);
    expect(stateOf(tester, app).status, PushStatus.off);
    expect(stateOf(tester, app).enabled, isFalse);
    expect(await pref(tester, app, 'push.device.${adminUser.id}'), isNull);
  });

  appTest('logout deletes the device before signing out', (tester) async {
    final app = await boot(tester);
    await run(tester, controllerOf(tester, app).enable);

    await run(tester, () => app.container(tester).read(sessionProvider.notifier).logout());

    expect(server.devices, isEmpty);
    expect(push.unregisterCalls, 1);
    expect(app.container(tester).read(sessionProvider), isA<SessionSignedOut>());
    expect(stateOf(tester, app).available, isFalse);
    expect(await pref(tester, app, 'push.enabled.${adminUser.id}'), 'true');
  });

  appTest('an enabled admin registers again at app start', (tester) async {
    await tester.runAsync(() => db.kvDao.setPref('push.enabled.${adminUser.id}', 'true'));
    push.current = PushPermission.granted;
    final app = await boot(tester);

    expect(push.permissionRequests, 0);
    expect(push.registerCalls, 1);
    expect(server.devices, hasLength(1));
    expect(stateOf(tester, app).status, PushStatus.active);
  });

  appTest('a revoked permission at start shows the denied state', (tester) async {
    await tester.runAsync(() => db.kvDao.setPref('push.enabled.${adminUser.id}', 'true'));
    push.current = PushPermission.denied;
    final app = await boot(tester);

    expect(push.registerCalls, 0);
    expect(stateOf(tester, app).status, PushStatus.permissionDenied);
  });

  appTest('a non-admin never registers', (tester) async {
    final app = await boot(tester, session: const SessionSignedIn(testUser));
    expect(stateOf(tester, app).available, isFalse);

    await run(tester, controllerOf(tester, app).enable);

    expect(push.registerCalls, 0);
    expect(server.devices, isEmpty);
  });

  appTest('losing the admin role forgets the local device', (tester) async {
    final app = await boot(tester);
    await run(tester, controllerOf(tester, app).enable);

    app.container(tester).read(sessionProvider.notifier).updateUser(observerAdminId);
    await settle(tester);

    expect(stateOf(tester, app).available, isFalse);
    expect(await pref(tester, app, 'push.device.${adminUser.id}'), isNull);
  });

  for (final (status, code, expected) in [
    (403, 'forbidden', PushStatus.forbidden),
    (409, 'device_limit_reached', PushStatus.limitReached),
    (422, 'validation', PushStatus.failed),
  ]) {
    appTest('server $status $code shows $expected', (tester) async {
      server.failPost = (status: status, code: code);
      final app = await boot(tester);
      await run(tester, controllerOf(tester, app).enable);
      expect(stateOf(tester, app).status, expected);
      expect(await pref(tester, app, 'push.device.${adminUser.id}'), isNull);
    });
  }

  String location(WidgetTester tester, FeatureApp app) =>
      app.container(tester).read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  appTest('a tapped notification opens the validations screen in the app', (tester) async {
    final app = await boot(tester);
    push.emit(const PushTapped('/admin/unknown'));
    await settle(tester);
    expect(location(tester, app), '/settings');
    push.emit(const PushTapped(_pending));
    await settle(tester);

    expect(location(tester, app), '/admin/validations');
    final navigator = app.container(tester).read(externalNavigatorProvider) as RecordingExternalNavigator;
    expect(navigator.opened, isEmpty);
  });

  appTest('a cold start from a notification opens the validations once signed in', (tester) async {
    final app = FeatureApp(
      db,
      server.handle,
      session: const SessionSignedIn(adminUser),
      extra: [pushPlatformProvider.overrideWithValue(FakePushPlatform(launchRoute: _pending))],
    );
    await tester.pumpWidget(app.build());
    await settle(tester);
    expect(location(tester, app), '/admin/validations');
  });

  appTest('a tap is ignored for a non-admin', (tester) async {
    final app = await boot(tester, session: const SessionSignedIn(testUser));
    push.emit(const PushTapped(_pending));
    await settle(tester);
    expect(location(tester, app), '/settings');
  });

  test('only the pending accounts route is mapped', () {
    expect(adminPathForPushRoute(_pending), '/admin/validations');
    expect(adminPathForPushRoute('/admin/accounts'), isNull);
    expect(adminPathForPushRoute('/admin/accounts?status=active'), isNull);
    expect(adminPathForPushRoute('https://evil.example.test/admin/accounts?status=pending'), isNull);
    expect(adminPathForPushRoute('/map'), isNull);
  });
}

void appTest(String description, Future<void> Function(WidgetTester tester) body) {
  testWidgets(description, (tester) async {
    await body(tester);
    await disposeApp(tester);
  });
}
