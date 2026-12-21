import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P01 Inscription et consentement', (tester) async {
    final run = uniqueRun();
    final email = 'qa_$run@example.test';
    final pseudonym = 'qa_$run';
    await launchApp(tester);

    await qaStep(tester, 'P01.01', 'Lancer l\'app : écran de connexion', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      expect(fieldValue(tester, 'auth.login.email'), isEmpty);
      expect(fieldValue(tester, 'auth.login.password'), isEmpty);
    });

    await qaStep(tester, 'P01.02', 'Appuyer « Créer un compte »', () async {
      await tapQa(tester, 'auth.login.to_register');
      await waitFor(tester, byQa('auth.register.screen'));
    });

    await qaStep(tester, 'P01.03', 'Saisir email, pseudonyme et mot de passe trop court', () async {
      await enterQa(tester, 'auth.register.email', email);
      await enterQa(tester, 'auth.register.pseudonym', pseudonym);
      await enterQa(tester, 'auth.register.password', 'court');
      await expectTextIn(
        tester,
        'auth.register.password',
        contains('10 caractères minimum'),
      );
      expect(await enabled(tester, 'auth.register.submit'), isFalse);
    });

    await qaStep(tester, 'P01.04', 'Remplacer le mot de passe par un mot de passe valide', () async {
      await enterQa(tester, 'auth.register.password', qaPassword);
      await tester.pump(const Duration(milliseconds: 200));
      await expectTextIn(tester, 'auth.register.password', isNot(contains('10 caractères minimum')),
      );
      expect(await enabled(tester, 'auth.register.submit'), isFalse);
    });

    await qaStep(tester, 'P01.05', 'Ouvrir la politique de confidentialité', () async {
      await tapQa(tester, 'auth.register.policy_link');
      await waitFor(tester, byQa('privacy.policy.version'));
      await expectTextIn(tester, 'privacy.policy.version', matches(RegExp(r'\d{4}-\d{2}-\d{2}')));
    });

    await qaStep(tester, 'P01.06', 'Revenir et cocher le consentement', () async {
      await goBack(tester);
      await waitFor(tester, byQa('auth.register.screen'));
      await tapQa(tester, 'auth.register.consent');
      await tester.pump(const Duration(milliseconds: 200));
      expect(await enabled(tester, 'auth.register.submit'), isTrue);
    });

    await qaStep(tester, 'P01.07', 'Créer le compte', () async {
      await tapQa(tester, 'auth.register.submit');
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P01.08', 'Se déconnecter puis réinscrire le même pseudonyme', () async {
      await logoutViaSettings(tester);
      await tapQa(tester, 'auth.login.to_register');
      await enterQa(tester, 'auth.register.email', 'qa_${run}_bis@example.test');
      await enterQa(tester, 'auth.register.pseudonym', pseudonym);
      await enterQa(tester, 'auth.register.password', qaPassword);
      await tapQa(tester, 'auth.register.consent');
      await tapQa(tester, 'auth.register.submit');
      await expectTextIn(
        tester,
        'auth.error',
        contains('Ce pseudonyme est déjà pris'),
      );
    });
    qaFinish();
  });
}
