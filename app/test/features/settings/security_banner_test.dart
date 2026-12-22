import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/connectivity_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/settings/security_banner.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/fake_adapter.dart';
import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'settings_support.dart';

Map<String, Object?> _event(String kind, DateTime at, {bool byAdmin = false, String? reason}) => {
  'kind': kind,
  'at': at.toUtc().toIso8601String(),
  'by_admin': byAdmin,
  'reason': reason,
};

void main() {
  late AppDatabase db;
  late FakeServer server;
  late FakeAdapter adapter;
  final now = DateTime.utc(2026, 12, 21, 10);

  setUp(() {
    LocaleSettings.setLocale(AppLocale.fr);
    db = memoryDatabase();
    server = FakeServer();
    adapter = FakeAdapter(handlerOf(server));
  });
  tearDown(() => db.close());

  ProviderContainer container({bool online = true}) {
    final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
    final c = ProviderContainer(
      overrides: [
        ...testOverrides(db),
        dioProvider.overrideWithValue(dio),
        clockProvider.overrideWithValue(FixedClock(now)),
        connectivityProvider.overrideWithValue(FakeConnectivity(online: online)),
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  Future<SecurityBannerState?> load(ProviderContainer c) async {
    c.listen(securityBannerProvider, (_, _) {});
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    return c.read(securityBannerProvider);
  }

  test('shows the latest unseen event that the user did not perform', () async {
    server.events = [
      _event('password_changed', DateTime.utc(2026, 12, 1)),
      _event('password_reset_by_admin', DateTime.utc(2026, 12, 18, 9), byAdmin: true),
      _event('mfa_enabled', DateTime.utc(2026, 12, 20)),
    ];
    final banner = await load(container());
    expect(banner, isNotNull);
    expect(banner!.event.kind, 'password_reset_by_admin');
    expect(
      banner.message,
      'Votre mot de passe a été réinitialisé par un administrateur le 18 décembre 2026',
    );
  });

  test('events the user performs in the app never raise the banner', () async {
    server.events = [
      _event('registered', DateTime.utc(2026, 12, 20)),
      _event('mfa_enabled', DateTime.utc(2026, 12, 20)),
      _event('recovery_codes_regenerated', DateTime.utc(2026, 12, 20)),
      _event('deletion_requested', DateTime.utc(2026, 12, 20)),
    ];
    expect(await load(container()), isNull);
  });

  test('old events are ignored when nothing was ever seen', () async {
    server.events = [_event('mfa_reset_by_admin', DateTime.utc(2026, 10, 1), byAdmin: true)];
    expect(await load(container()), isNull);
  });

  test('dismiss stores the seen time and a new event brings the banner back', () async {
    server.events = [_event('mfa_reset_by_admin', DateTime.utc(2026, 12, 19), byAdmin: true)];
    final first = container();
    expect((await load(first))!.message, contains('Double authentification réinitialisée'));
    await first.read(securityBannerProvider.notifier).dismiss();
    expect(first.read(securityBannerProvider), isNull);
    expect(await db.kvDao.pref(prefSecurityEventsSeen), isNotNull);

    expect(await load(container()), isNull);

    server.events.add(_event('suspended', DateTime.utc(2026, 12, 20, 8), byAdmin: true));
    final third = await load(container());
    expect(third!.event.kind, 'suspended');
    expect(third.message, 'Votre compte a été suspendu le 20 décembre 2026');
  });

  test('never queries the server while offline', () async {
    server.events = [_event('password_reset_by_admin', DateTime.utc(2026, 12, 19), byAdmin: true)];
    expect(await load(container(online: false)), isNull);
    expect(server.log, isNot(contains('GET /me/security-events')));
  });

  test('the journal acknowledges what it displays', () async {
    final events = [_event('password_reset_by_admin', DateTime.utc(2026, 12, 19), byAdmin: true)];
    server.events = events;
    final c = container();
    expect(await load(c), isNotNull);
    await c.read(securityBannerProvider.notifier).acknowledge();
    expect(c.read(securityBannerProvider), isNull);
    expect(await load(container()), isNull);
  });

  testWidgets('the notice carries the shell key, the action and a dismiss button', (tester) async {
    server.events = [_event('password_reset_by_admin', DateTime.utc(2026, 12, 19), byAdmin: true)];
    final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
    await tester.pumpWidget(
      TranslationProvider(
        child: ProviderScope(
          overrides: [
            ...testOverrides(db),
            dioProvider.overrideWithValue(dio),
            clockProvider.overrideWithValue(FixedClock(now)),
          ],
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Consumer(
              builder: (context, ref, _) =>
                  securityNoticeFor(ref, context) ?? const Text('none', key: ValueKey('none')),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(qa(SettingsKeys.banner), findsOneWidget);
    expect(find.textContaining('réinitialisé par un administrateur le 19 décembre 2026'), findsOneWidget);
    expect(find.text('Voir'), findsOneWidget);
    await tester.tap(qa(SettingsKeys.bannerDismiss));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 50));
    expect(qa(SettingsKeys.banner), findsNothing);
  });
}
