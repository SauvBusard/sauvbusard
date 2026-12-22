import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P52 Carte d\'adhérent : app', (tester) async {
    final run = uniqueRun();
    final pseudonym = 'qa_carte_app_$run';
    await launchApp(tester);

    Future<Map<String, dynamic>> meCard() async {
      final api = QaApi();
      await api.login(tester, pseudonym);
      final me = await api.get(tester, '/api/v1/me') as Map<String, dynamic>;
      return me['membership_card'] as Map<String, dynamic>;
    }

    Future<void> requestCard(String reason) async {
      final admin = await adminApi(tester);
      final id = await userIdOf(tester, pseudonym);
      await admin.post(tester, '/api/v1/admin/users/$id/membership-card/request', {'reason': reason});
    }

    Future<void> finishEditor() async {
      await waitFor(tester, byQa('photo_editor.done_bar'));
      await tapQa(tester, 'photo_editor.done_bar');
    }

    await qaStep(tester, 'P52.01', 'Inscription sans carte : création impossible', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await tapQa(tester, 'auth.login.to_register');
      await enterQa(tester, 'auth.register.pseudonym', pseudonym);
      await enterQa(tester, 'auth.register.password', qaPassword);
      await setSwitch(tester, 'auth.register.consent', true);
      await setSwitch(tester, 'auth.register.rules', true);
      await revealQa(tester, 'auth.register.card');
      expect(await enabled(tester, 'auth.register.submit'), isFalse);
    });

    await qaStep(tester, 'P52.02', 'Prendre la carte en photo', () async {
      await revealQa(tester, 'auth.register.card.camera');
      await tapQa(tester, 'auth.register.card.camera');
      await revealQa(tester, 'auth.register.card.preview');
      expect(await enabled(tester, 'auth.register.submit'), isTrue);
    });

    await qaStep(tester, 'P52.03', 'Retoucher : pivoter puis terminer', () async {
      await tapQa(tester, 'auth.register.card.edit');
      await waitFor(tester, byQa('photo_editor.rotate'));
      await tapQa(tester, 'photo_editor.rotate');
      await tapQa(tester, 'photo_editor.done');
      await revealQa(tester, 'auth.register.card.preview');
    });

    await qaStep(tester, 'P52.04', 'Envoi de la carte en échec : codes affichés, réessayer', () async {
      httpClient(tester).failNext('/me/membership-card', 503);
      await tapQa(tester, 'auth.register.submit');
      await waitFor(tester, byQa('auth.recovery_codes.screen'));
      await waitFor(tester, byQa('auth.recovery_codes.card_retry'));
      await expectTextIn(tester, 'auth.recovery_codes.card_status', contains('n\'a pas pu être envoyée'));
      expect((await meCard())['state'], 'missing');
    });

    await qaStep(tester, 'P52.05', 'Continuer : écran d\'attente avec la carte à envoyer', () async {
      await setSwitch(tester, 'auth.recovery_codes.confirm', true);
      await tapQa(tester, 'auth.recovery_codes.continue');
      await waitFor(tester, byQa('pending.status'));
      await expectTextIn(tester, 'pending.card.status', contains('Il reste à envoyer votre carte'));
    });

    await qaStep(tester, 'P52.06', 'Envoyer la carte depuis la galerie', () async {
      final before = await localObservationIds(tester);
      await tapQa(tester, 'pending.card.send');
      await tapQa(tester, 'pending.card.gallery');
      await finishEditor();
      await waitFor(tester, find.textContaining('Carte d\'adhérent envoyée'));
      expect((await meCard())['state'], 'submitted');
      expect(await localObservationIds(tester), before);
      await expectPending(tester, 0);
    });

    await qaStep(tester, 'P52.07', 'Hors ligne : remplacer la carte est refusé sans file', () async {
      await setOnline(tester, false);
      httpClient(tester).offline = true;
      await tapQa(tester, 'pending.card.send');
      await tapQa(tester, 'pending.card.gallery');
      await finishEditor();
      await waitFor(tester, byQa('pending.card.error'));
      await expectTextIn(tester, 'pending.card.error', contains('Pas de connexion'));
      await waitFor(tester, byQa('pending.card.retry'));
      await expectPending(tester, 0);
      httpClient(tester).offline = false;
      await setOnline(tester, true);
    });

    await qaStep(tester, 'P52.08', 'Validation par l\'administrateur : accès à l\'app', () async {
      await approveAccount(tester, pseudonym);
      await tapQa(tester, 'pending.refresh');
      await waitFor(tester, byQa('shell.nav.map'));
      expect((await meCard())['state'], 'verified');
    });

    await qaStep(tester, 'P52.09', 'Nouvelle carte demandée : bandeau non bloquant', () async {
      await requestCard('expired');
      await relaunchApp(tester);
      await waitFor(tester, byQa('shell.card_banner'));
      await expectTextIn(tester, 'shell.card_banner', contains('administrateur demande'));
      expect(byQa('shell.nav.map'), findsOneWidget);
    });

    await qaStep(tester, 'P52.10', 'Envoyer la nouvelle carte depuis le bandeau', () async {
      await tapQa(tester, 'shell.card_banner.send');
      await waitFor(tester, byQa('membership_card.screen'));
      await waitFor(tester, byQa('membership_card.replace.confirm'));
      await tapQa(tester, 'membership_card.replace.confirm');
      await waitFor(tester, byQa('membership_card.gallery'));
      await tapQa(tester, 'membership_card.gallery');
      await finishEditor();
      await waitFor(tester, find.textContaining('en attente de vérification'));
      await expectTextIn(tester, 'membership_card.status', contains('Envoyée le'));
      await goBack(tester);
      await expectAbsent(tester, 'shell.card_banner');
    });

    await qaStep(tester, 'P52.11', 'Voir ma carte', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.membership_card');
      await waitFor(tester, byQa('membership_card.screen'));
      await tapQa(tester, 'membership_card.replace');
      await waitFor(tester, byQa('membership_card.replace.confirm'));
      await tapQa(tester, 'membership_card.replace.cancel');
      await tapQa(tester, 'membership_card.view');
      await waitFor(tester, byQa('membership_card.viewer'));
      await expectAbsent(tester, 'membership_card.viewer.error');
      await tapQa(tester, 'membership_card.viewer.close');
      await goBack(tester);
    });

    await qaStep(tester, 'P52.12', 'Politique de confidentialité : section carte', () async {
      await tapQa(tester, 'settings.privacy_policy');
      await waitFor(tester, byQa('privacy.screen'));
      expect(find.textContaining('Carte d\'adhérent LPO'), findsWidgets);
    });
    qaFinish();
  });
}
