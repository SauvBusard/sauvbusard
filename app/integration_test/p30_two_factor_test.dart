import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> mfaLogin(WidgetTester tester, String pseudonym, String secret, {String? code}) async {
  await loginFromLoginScreen(tester, pseudonym);
  await waitFor(tester, byQa('auth.mfa.screen'));
  await enterQa(tester, 'auth.mfa.code', code ?? await nextTotp(tester, secret));
}

void main() {
  initBinding();

  testWidgets('P30 Double authentification', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    late String secret;
    late List<String> codes;

    await qaStep(tester, 'P30.01', 'Activer : mot de passe puis QR et clé', () async {
      await openSecurity(tester);
      await expectTextIn(tester, 'security.mfa.status', contains('Double authentification inactive'));
      await tapQa(tester, 'security.mfa.enable');
      await enterQa(tester, 'security.mfa.password', qaPassword);
      await tapQa(tester, 'security.mfa.password.submit');
      await waitFor(tester, byQa('security.mfa.qr'));
      await waitFor(tester, byQa('security.mfa.secret'));
      secret = textIn(tester, 'security.mfa.secret').replaceAll(RegExp('[^A-Z2-7]'), '');
      expect(secret, hasLength(32));
      expect(find.text('Ajouter à mon gestionnaire de mots de passe'), findsOneWidget);
    });

    await qaStep(tester, 'P30.02', 'Premier code : codes de secours, 2FA active', () async {
      expectAutofill(tester, 'security.mfa.code', [AutofillHints.oneTimeCode], keyboard: TextInputType.number);
      final code = await nextTotp(tester, secret);
      await enterQa(tester, 'security.mfa.code', '${code.substring(0, 3)} ${code.substring(3)}');
      await waitFor(tester, byQa('auth.recovery_codes.list'));
      codes = listedRecoveryCodes(tester);
      expect(codes, hasLength(10));
      await setSwitch(tester, 'auth.recovery_codes.confirm', true);
      await tapQa(tester, 'auth.recovery_codes.continue');
      await waitFor(tester, byQa('security.mfa.status'));
      await expectTextIn(tester, 'security.mfa.status', contains('Double authentification active'));
    });

    await qaStep(tester, 'P30.03', 'Reconnexion avec le code de l\'application', () async {
      await goBack(tester);
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'obs_alice');
      await waitFor(tester, byQa('auth.mfa.screen'));
      expectAutofill(tester, 'auth.mfa.code', [AutofillHints.oneTimeCode], keyboard: TextInputType.number);
      await enterQa(tester, 'auth.mfa.code', await nextTotp(tester, secret));
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P30.04', 'Code faux', () async {
      await logoutViaSettings(tester);
      await mfaLogin(tester, 'obs_alice', secret, code: '000000');
      await waitFor(tester, byQa('auth.error'));
      await expectTextIn(tester, 'auth.error', contains('Code incorrect'));
    });

    await qaStep(tester, 'P30.05', 'Code de secours', () async {
      await tapQa(tester, 'auth.mfa.use_recovery');
      await enterQa(tester, 'auth.mfa.code', codes[0]);
      await tapQa(tester, 'auth.mfa.submit');
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P30.06', 'Hors ligne : relance sans code', () async {
      await setOnline(tester, false);
      await relaunchApp(tester);
      await waitFor(tester, byQa('shell.nav.map'));
      expect(byQa('auth.mfa.screen'), findsNothing);
      await tapQa(tester, 'shell.nav.mine');
      await quickCapture(tester);
      await expectPending(tester, 1);
    });

    await qaStep(tester, 'P30.07', 'Réseau rétabli : synchro sans nouveau code', () async {
      await setOnline(tester, true);
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      expect(byQa('auth.mfa.screen'), findsNothing);
    });

    await qaStep(tester, 'P30.08', 'Désactiver la double authentification', () async {
      await openSecurity(tester);
      await tapQa(tester, 'security.mfa.disable');
      await enterQa(tester, 'security.mfa.disable.password', qaPassword);
      await enterQa(tester, 'security.mfa.disable.code', await nextTotp(tester, secret));
      await tapQa(tester, 'security.mfa.disable.confirm');
      await waitFor(tester, byQa('security.mfa.enable'));
      await expectTextIn(tester, 'security.mfa.status', contains('Double authentification inactive'));
    });

    await qaStep(tester, 'P30.09', 'Réinitialisation par un administrateur', () async {
      final bruno = QaApi();
      await bruno.login(tester, 'obs_bruno');
      final setup = await bruno.post(tester, '/api/v1/me/2fa/setup', {'password': qaPassword}) as Map<String, dynamic>;
      final brunoSecret = setup['secret'] as String;
      await bruno.post(tester, '/api/v1/me/2fa/enable', {'code': await nextTotp(tester, brunoSecret)});
      final admin = await adminApi(tester);
      final id = await userIdOf(tester, 'obs_bruno');
      await admin.delete(tester, '/api/v1/admin/users/$id/2fa');
      await goBack(tester);
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'obs_bruno');
      await waitFor(tester, byQa('shell.nav.map'));
      expect(byQa('auth.mfa.screen'), findsNothing);
      await waitFor(tester, byQa('security.banner'));
      await expectTextIn(tester, 'security.banner', contains('Double authentification réinitialisée par un administrateur'));
    });

    await qaStep(tester, 'P30.10', 'API : administrateur sans 2FA', () async {
      final name = 'qa_admin_${uniqueRun()}';
      final account = await createAccount(tester, name);
      final admin = await adminApi(tester);
      final id = await userIdOf(tester, name);
      await admin.put(tester, '/api/v1/admin/users/$id/role', {'role': 'admin'});
      final fresh = QaApi();
      await fresh.login(tester, name);
      expect(account, isNotNull);
      final (status, body) = await fresh.raw(tester, 'GET', '/api/v1/admin/summary');
      expect(status, 403);
      expect((body as Map)['code'], 'mfa_enrolment_required');
    });
    qaFinish();
  });
}
