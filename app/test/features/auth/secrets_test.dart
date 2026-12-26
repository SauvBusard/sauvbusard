import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'auth_support.dart';

Future<String> dumpDatabase(AppDatabase db) async {
  final buffer = StringBuffer();
  for (final table in db.allTables) {
    final rows = await db.select(table).get();
    for (final row in rows) {
      buffer.writeln(row);
    }
  }
  return buffer.toString();
}

void main() {
  late AppDatabase db;
  late List<String> logs;
  late DebugPrintCallback originalDebugPrint;

  setUp(() {
    db = memoryDatabase();
    logs = [];
    originalDebugPrint = debugPrint;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async => null);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
    return db.close();
  });

  Future<void> expectNoTrace(
    WidgetTester tester,
    FeatureApp app,
    List<String> secrets,
  ) async {
    final container = app.container(tester);
    final store = container.read(tokenStoreProvider) as MemoryTokenStore;
    final refresh = await store.readRefreshToken() ?? '';
    final user = await store.readUserJson() ?? '';
    final tables = await tester.runAsync(() => dumpDatabase(db)) ?? '';
    final kv = container.read(kvDaoProvider);
    final owner = await tester.runAsync(() => kv.pref('owner_id')) ?? '';
    for (final secret in secrets) {
      expect(refresh.contains(secret), isFalse, reason: 'refresh token holds $secret');
      expect(user.contains(secret), isFalse, reason: 'cached user holds $secret');
      expect(tables.contains(secret), isFalse, reason: 'database holds $secret');
      expect(owner.contains(secret), isFalse, reason: 'prefs hold $secret');
      expect(logs.any((l) => l.contains(secret)), isFalse, reason: 'debugPrint holds $secret');
    }
  }

  testWidgets('recovery codes never reach stores or logs', (tester) async {
    final printed = <String>[];
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    await runZoned(
      () async {
        await bigSurface(tester);
        final app = FeatureApp(
          db,
          routes({
            'POST /auth/register': (_) =>
                ok(tokenJson(user: userJson(status: 'pending'), codes: codes10)),
            'GET /me': (_) => ok(userJson(status: 'pending')),
          }),
          session: const SessionSignedOut(),
        );
        await app.open(tester, '/register');
        await type(tester, AuthKeys.registerFirstName, 'Alice');
        await type(tester, AuthKeys.registerLastName, 'Fictive');
        await type(tester, AuthKeys.registerEmail, 'alice@example.test');
        await type(tester, AuthKeys.registerPseudonym, 'qa_run1');
        await type(tester, AuthKeys.registerPassword, 'Busard-QA-2026!');
        await press(tester, AuthKeys.registerConsent);
        await press(tester, AuthKeys.registerRules);
        await press(tester, AuthKeys.registerSubmit);
        expect(app.container(tester).read(pendingRecoveryCodesProvider), codes10);
        await press(tester, AuthKeys.recoveryCodesCopy);
        await press(tester, AuthKeys.recoveryCodesShare);
        await tester.pump(const Duration(seconds: 5));
        await expectNoTrace(tester, app, [...codes10, 'Busard-QA-2026!']);
        await press(tester, AuthKeys.recoveryCodesConfirm);
        await press(tester, AuthKeys.recoveryCodesContinue);
        expect(app.container(tester).read(pendingRecoveryCodesProvider), isNull);
        await expectNoTrace(tester, app, [...codes10, 'Busard-QA-2026!']);
        await disposeApp(tester);
      },
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => printed.add(line),
      ),
    );
    debugPrint = originalDebugPrint;
    for (final code in codes10) {
      expect(printed.any((l) => l.contains(code)), isFalse);
    }
    expect(printed.any((l) => l.contains('Busard-QA-2026!')), isFalse);
  });

  testWidgets('mfa token and TOTP code never reach stores or logs', (tester) async {
    final printed = <String>[];
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    await runZoned(
      () async {
        await bigSurface(tester);
        final app = FeatureApp(
          db,
          routes({
            'POST /auth/login': (_) => ok({
              'mfa_required': true,
              'mfa_token': 'mfa-token-xyz',
              'expires_in': 300,
            }),
            'POST /auth/login/mfa': (_) =>
                ok(tokenJson(user: userJson(totp: true))),
          }),
          session: const SessionSignedOut(),
        );
        await app.open(tester, '/login');
        await type(tester, AuthKeys.loginEmail, 'obs_alice');
        await type(tester, AuthKeys.loginPassword, 'Busard-QA-2026!');
        await press(tester, AuthKeys.loginSubmit);
        await type(tester, AuthKeys.mfaCode, '482913');
        await settle(tester);
        expect(app.container(tester).read(sessionProvider), isA<SessionSignedIn>());
        await expectNoTrace(tester, app, ['mfa-token-xyz', '482913', 'Busard-QA-2026!']);
        await disposeApp(tester);
      },
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => printed.add(line),
      ),
    );
    debugPrint = originalDebugPrint;
    for (final secret in ['mfa-token-xyz', '482913', 'Busard-QA-2026!']) {
      expect(printed.any((l) => l.contains(secret)), isFalse);
    }
  });
}
