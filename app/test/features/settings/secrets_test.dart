import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/settings/security_screen.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'settings_support.dart';

Future<String> _dumpDatabase(AppDatabase db) async {
  final buffer = StringBuffer();
  for (final table in db.allTables) {
    final rows = await db.customSelect('SELECT * FROM ${table.actualTableName}').get();
    for (final row in rows) {
      buffer.writeln('${table.actualTableName}: ${row.data}');
    }
  }
  return buffer.toString();
}

void main() {
  late AppDatabase db;
  late FakeServer server;

  setUp(() {
    db = memoryDatabase();
    server = FakeServer();
  });
  tearDown(() => db.close());

  testWidgets('2FA material never reaches storage nor logs and is cleared on leaving', (tester) async {
    await tallScreen(tester, height: 2400);
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = originalDebugPrint);
    String? clipboard;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        clipboard = (call.arguments as Map)['text'] as String?;
        return null;
      }
      if (call.method == 'Clipboard.getData') return {'text': clipboard};
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    late FeatureApp app;
    late TextEditingController passwordController;
    late TextEditingController codeController;
    await runZoned(
      () async {
        app = FeatureApp(db, handlerOf(server));
        await app.open(tester, '/settings/security');
        await tapQa(tester, SettingsKeys.mfaEnable);
        await type(tester, SettingsKeys.mfaPassword, server.password);
        await tapQa(tester, SettingsKeys.mfaPasswordSubmit);

        final steps = tester.widget<MfaEnrolmentSteps>(find.byType(MfaEnrolmentSteps));
        passwordController = steps.password;
        codeController = steps.code;
        expect(passwordController.text, isEmpty);

        await tapQa(tester, SettingsKeys.mfaCopy);
        expect(clipboard, totpSecret);
        await type(tester, SettingsKeys.mfaCode, '000000');
        await tapQa(tester, SettingsKeys.mfaConfirm);
        expect(codeController.text, '000000');

        app.container(tester).read(routerProvider).go('/settings');
        await settle(tester);
      },
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => logs.add(line),
      ),
    );

    expect(find.byType(MfaEnrolmentSteps), findsNothing);
    expect(find.textContaining('JBSW'), findsNothing);
    expect(codeController.text, isEmpty);
    expect(passwordController.text, isEmpty);
    expect(clipboard, '');

    final container = app.container(tester);
    final store = container.read(tokenStoreProvider) as MemoryTokenStore;
    final stored = [
      await store.readRefreshToken(),
      await store.readUserJson(),
      await _dumpDatabase(db),
    ].join('\n');
    final secrets = [
      totpSecret,
      otpauthUri,
      server.password,
      '000000',
      server.goodCode,
      ...recoveryCodes,
    ];
    for (final secret in secrets) {
      expect(stored.contains(secret), isFalse, reason: 'storage leaks $secret');
      expect(logs.join('\n').contains(secret), isFalse, reason: 'logs leak $secret');
    }
    await disposeApp(tester);
  });

  testWidgets('recovery codes and the code of a finished enrolment stay out of storage', (tester) async {
    await tallScreen(tester, height: 2400);
    final logs = <String>[];
    final originalDebugPrint = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = originalDebugPrint);
    final app = FeatureApp(db, handlerOf(server));
    await app.open(tester, '/settings/security');
    await tapQa(tester, SettingsKeys.mfaEnable);
    await type(tester, SettingsKeys.mfaPassword, server.password);
    await tapQa(tester, SettingsKeys.mfaPasswordSubmit);
    await type(tester, SettingsKeys.mfaCode, server.goodCode);
    await tapQa(tester, SettingsKeys.mfaConfirm);
    expect(qa('auth.recovery_codes.screen'), findsOneWidget);

    final store = app.container(tester).read(tokenStoreProvider) as MemoryTokenStore;
    final stored = [
      await store.readRefreshToken(),
      await store.readUserJson(),
      await _dumpDatabase(db),
      logs.join('\n'),
    ].join('\n');
    for (final secret in [totpSecret, otpauthUri, server.password, server.goodCode, ...recoveryCodes]) {
      expect(stored.contains(secret), isFalse, reason: secret);
    }
    await disposeApp(tester);
  });
}
