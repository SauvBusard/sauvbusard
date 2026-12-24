import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P02 Connexion, erreurs, re-consentement', (tester) async {
    await launchApp(tester);

    await qaStep(tester, 'P02.01', 'Mauvais mot de passe', () async {
      await loginFromLoginScreen(tester, 'obs_alice', password: 'mauvais-mdp-123');
      await expectTextIn(tester, 'auth.error', contains('Pseudonyme ou mot de passe incorrect'));
    });

    await qaStep(tester, 'P02.02', 'Bon mot de passe', () async {
      expectAutofill(tester, 'auth.login.email', [AutofillHints.username]);
      expectAutofill(tester, 'auth.login.password', [AutofillHints.password]);
      await enterQa(tester, 'auth.login.password', qaPassword);
      expect(fieldValue(tester, 'auth.login.password'), qaPassword);
      expect(fieldValue(tester, 'auth.login.email'), 'obs_alice');
      await tapQa(tester, 'auth.login.submit');
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P02.03', 'Se connecter avec un compte à re-consentir', () async {
      await logoutViaSettings(tester);
      await tapQa(tester, 'auth.login.diagnostic');
      await waitFor(tester, byQa('diagnostic.sheet.export'));
      final before = fileSaver(tester).saved.length;
      await tapQa(tester, 'diagnostic.sheet.export');
      await waitFor(tester, byQa('file.saved'));
      expect(fileSaver(tester).saved.length, before + 1);
      await tapQa(tester, 'auth.login.diagnostic');
      await tapQa(tester, 'diagnostic.sheet.copy');
      await waitFor(tester, byQa('diagnostic.copied'));
      await loginFromLoginScreen(tester, 'obs_ancien');
      await waitFor(tester, byQa('consent.screen'));
      expect(find.text('Nouvelle politique de confidentialité'), findsWidgets);
    });

    await qaStep(tester, 'P02.04', 'Accepter la nouvelle politique', () async {
      await tapQa(tester, 'consent.accept');
      await waitFor(tester, byQa('shell.nav.map'));
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'obs_ancien');
      await waitFor(tester, byQa('shell.nav.map'));
      expect(byQa('consent.screen'), findsNothing);
    });
    qaFinish();
  });
}
