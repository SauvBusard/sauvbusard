import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const newPassword = 'Nouveau-QA-2026!';

List<String> recoveryCodesOf(String pseudonym) {
  final dataset = jsonDecode(File('${Directory.current.path}/../qa/seed/dataset.json').readAsStringSync())
      as Map<String, dynamic>;
  final user = (dataset['users'] as List).cast<Map<String, dynamic>>().firstWhere((u) => u['pseudonym'] == pseudonym);
  return (user['recovery_codes'] as List).cast<String>();
}

Future<void> recoverInApp(
  WidgetTester tester,
  String pseudonym,
  String code, {
  String password = newPassword,
}) async {
  await enterQa(tester, 'recover.login', pseudonym);
  await enterQa(tester, 'recover.code', code);
  await enterQa(tester, 'recover.new_password', password);
  await enterQa(tester, 'recover.confirm_password', password);
  await tapQa(tester, 'recover.submit');
}

void main() {
  initBinding();

  testWidgets('P29 Mot de passe oublié sans email', (tester) async {
    final aliceCodes = recoveryCodesOf('obs_alice');
    final brunoCodes = recoveryCodesOf('obs_bruno');
    final bruno = QaApi();
    await bruno.login(tester, 'obs_bruno');
    final oldBrunoRefresh = bruno.refreshToken!;
    await launchApp(tester);

    await qaStep(tester, 'P29.01', 'Mot de passe oublié', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await tapQa(tester, 'auth.login.forgot');
      await waitFor(tester, byQa('recover.screen'));
      expect(byQa('recover.login'), findsOneWidget);
      expect(byQa('recover.code'), findsOneWidget);
      expect(byQa('recover.new_password'), findsOneWidget);
    });

    await qaStep(tester, 'P29.02', 'Alice avec un code de secours', () async {
      await recoverInApp(tester, 'obs_alice', aliceCodes[0]);
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P29.03', 'API : le même code est refusé', () async {
      final anonymous = QaApi();
      final (status, body) = await anonymous.raw(
        tester,
        'POST',
        '/api/v1/auth/recover',
        authenticated: false,
        json: {'login': 'obs_alice', 'code': aliceCodes[0], 'new_password': newPassword},
      );
      expect(status, 401);
      expect((body as Map)['code'], 'recovery_invalid');
    });

    await qaStep(tester, 'P29.04', 'Codes faux : verrouillage', () async {
      await logoutViaSettings(tester);
      await tapQa(tester, 'auth.login.forgot');
      await waitFor(tester, byQa('recover.screen'));
      var locked = false;
      for (var i = 0; i < 6 && !locked; i++) {
        await recoverInApp(tester, 'obs_novice', 'aaaa-bbbb-c${i}cc');
        await waitFor(tester, byQa('recover.error'));
        locked = textIn(tester, 'recover.error').contains('Trop d\'essais');
        if (!locked) await tester.pump(const Duration(milliseconds: 300));
      }
      expect(locked, isTrue);
      await expectTextIn(tester, 'recover.error', contains('réessayez dans une heure'));
    });

    await qaStep(tester, 'P29.05', 'Code administrateur pour Bruno', () async {
      final admin = await adminApi(tester);
      final id = await userIdOf(tester, 'obs_bruno');
      final issued = await admin.post(tester, '/api/v1/admin/users/$id/reset-code', <String, dynamic>{}) as Map;
      resetCode = issued['code'] as String;
      await recoverInApp(tester, 'obs_bruno', resetCode);
      await waitFor(tester, byQa('shell.nav.map'));
      await waitFor(tester, byQa('security.banner'));
      await expectTextIn(
        tester,
        'security.banner',
        contains('Votre mot de passe a été réinitialisé par un administrateur le'),
      );
    });

    await qaStep(tester, 'P29.06', 'API : code et ancienne session invalides', () async {
      final anonymous = QaApi();
      final (status, body) = await anonymous.raw(
        tester,
        'POST',
        '/api/v1/auth/recover',
        authenticated: false,
        json: {'login': 'obs_bruno', 'code': resetCode, 'new_password': newPassword},
      );
      expect(status, 401);
      expect((body as Map)['code'], 'recovery_invalid');
      final (refreshStatus, refreshBody) = await anonymous.raw(
        tester,
        'POST',
        '/api/v1/auth/refresh',
        authenticated: false,
        json: {'refresh_token': oldBrunoRefresh},
      );
      expect(refreshStatus, 401);
      expect((refreshBody as Map)['code'], anyOf('refresh_invalid', 'refresh_reused'));
    });

    await qaStep(tester, 'P29.07', 'Régénérer les codes de secours', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.security');
      await waitFor(tester, byQa('settings.security.screen'));
      await tapQa(tester, 'security.recovery_codes.regenerate');
      await enterQa(tester, 'security.recovery.password', newPassword);
      await tapQa(tester, 'security.recovery.submit');
      await waitFor(tester, byQa('auth.recovery_codes.list'));
      final anonymous = QaApi();
      final (status, body) = await anonymous.raw(
        tester,
        'POST',
        '/api/v1/auth/recover',
        authenticated: false,
        json: {'login': 'obs_bruno', 'code': brunoCodes[1], 'new_password': newPassword},
      );
      expect(status, 401, reason: '$body');
      expect((body as Map)['code'], 'recovery_invalid');
    });
    qaFinish();
  });
}

String resetCode = '';
