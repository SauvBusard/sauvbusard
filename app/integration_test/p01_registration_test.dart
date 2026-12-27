import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P01 Inscription et consentement', (tester) async {
    final run = uniqueRun();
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

    await qaStep(tester, 'P01.02b', 'Saisir prénom, nom et une adresse e-mail invalide puis valide', () async {
      await enterQa(tester, 'auth.register.first_name', 'Prénom');
      await enterQa(tester, 'auth.register.last_name', 'Fictif');
      await enterQa(tester, 'auth.register.email', 'pas-une-adresse');
      await expectTextIn(tester, 'auth.register.email.error', contains('Adresse e-mail invalide.'));
      await enterQa(tester, 'auth.register.email', '$pseudonym@example.test');
      await waitGone(tester, byQa('auth.register.email.error'));
    });

    await qaStep(tester, 'P01.02c', 'Lire l\'aide du pseudonyme et la jauge avant toute saisie', () async {
      expect(find.textContaining('3 à 32 caractères, sans espace ni accent'), findsOneWidget);
      await expectTextIn(tester, 'auth.register.password.gauge', equals('10 caractères minimum'));
    });

    await qaStep(
      tester,
      'P01.03',
      'Pseudonyme avec accent, avec espace, trop court, puis mot de passe trop court',
      () async {
        await enterQa(tester, 'auth.register.pseudonym', 'qaé');
        await expectTextIn(tester, 'auth.register.pseudonym.error', contains('« é » n\'est pas autorisé'));
        await enterQa(tester, 'auth.register.pseudonym', 'qa b');
        await expectTextIn(tester, 'auth.register.pseudonym.error', contains('« espace » n\'est pas autorisé'));
        await enterQa(tester, 'auth.register.pseudonym', 'qa');
        await waitGone(tester, byQa('auth.register.pseudonym.error'));
        await enterQa(tester, 'auth.register.password', 'court');
        await expectTextIn(tester, 'auth.register.pseudonym.error', equals('Encore 1 caractère (3 minimum)'));
        await expectTextIn(tester, 'auth.register.password.gauge', equals('Encore 5 caractères'));
        await waitGone(tester, byQa('auth.register.password.error'));
        expect(await enabled(tester, 'auth.register.submit'), isFalse);
      },
    );

    await qaStep(tester, 'P01.04', 'Remplacer le pseudonyme et le mot de passe par des valeurs valides', () async {
      await enterQa(tester, 'auth.register.pseudonym', pseudonym);
      await waitGone(tester, byQa('auth.register.pseudonym.error'));
      await enterQa(tester, 'auth.register.password', qaPassword);
      await expectTextIn(tester, 'auth.register.password.gauge', equals('Longueur suffisante'));
      expect(await enabled(tester, 'auth.register.submit'), isFalse);
    });

    await qaStep(tester, 'P01.04b', 'Carte d\'adhérent absente : création impossible', () async {
      await setSwitch(tester, 'auth.register.consent', true);
      await setSwitch(tester, 'auth.register.rules', true);
      await revealQa(tester, 'auth.register.card');
      expect(await enabled(tester, 'auth.register.submit'), isFalse);
      await setSwitch(tester, 'auth.register.consent', false);
      await setSwitch(tester, 'auth.register.rules', false);
    });

    await qaStep(tester, 'P01.04c', 'Photographier la carte (faux appareil)', () async {
      await revealQa(tester, 'auth.register.card.camera');
      await tapQa(tester, 'auth.register.card.camera');
      await revealQa(tester, 'auth.register.card.preview');
      await expectAbsent(tester, 'auth.register.card.error');
    });

    await qaStep(tester, 'P01.05', 'Ouvrir la politique de confidentialité', () async {
      await tapQa(tester, 'auth.register.policy_link');
      await waitFor(tester, byQa('privacy.policy.version'));
      await expectTextIn(tester, 'privacy.policy.version', matches(RegExp(r'\d{4}-\d{2}-\d{2}')));
    });

    await qaStep(tester, 'P01.06', 'Revenir et cocher le consentement puis les règles', () async {
      await goBack(tester);
      await waitFor(tester, byQa('auth.register.screen'));
      await setSwitch(tester, 'auth.register.consent', true);
      expect(await enabled(tester, 'auth.register.submit'), isFalse);
      await setSwitch(tester, 'auth.register.rules', true);
      expect(await enabled(tester, 'auth.register.submit'), isTrue);
    });

    await qaStep(tester, 'P01.07', 'Créer le compte : codes de secours puis attente', () async {
      await tapQa(tester, 'auth.register.submit');
      await waitFor(tester, byQa('auth.recovery_codes.screen'));
      await waitFor(tester, byQa('auth.recovery_codes.card_status'));
      await expectTextIn(tester, 'auth.recovery_codes.card_status', contains('Carte d\'adhérent envoyée'));
      await setSwitch(tester, 'auth.recovery_codes.confirm', true);
      await tapQa(tester, 'auth.recovery_codes.continue');
      await waitFor(tester, byQa('pending.status'));
    });

    await qaStep(tester, 'P01.08', 'Se déconnecter puis réinscrire le même pseudonyme', () async {
      await logoutViaSettings(tester);
      await tapQa(tester, 'auth.login.to_register');
      await enterQa(tester, 'auth.register.first_name', 'Prénom');
      await enterQa(tester, 'auth.register.last_name', 'Fictif');
      await enterQa(tester, 'auth.register.email', '${pseudonym}_bis@example.test');
      await enterQa(tester, 'auth.register.pseudonym', pseudonym);
      await enterQa(tester, 'auth.register.password', qaPassword);
      await revealQa(tester, 'auth.register.card.camera');
      await tapQa(tester, 'auth.register.card.camera');
      await revealQa(tester, 'auth.register.card.preview');
      await setSwitch(tester, 'auth.register.consent', true);
      await setSwitch(tester, 'auth.register.rules', true);
      await tapQa(tester, 'auth.register.submit');
      await expectTextIn(tester, 'auth.error', contains('Ce pseudonyme est déjà pris'));
    });
    qaFinish();
  });
}
