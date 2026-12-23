import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P28 Validation de compte', (tester) async {
    final pseudonym = 'qa_att_${uniqueRun()}';
    await launchApp(tester);

    await qaStep(tester, 'P28.01', 'Inscription : codes de secours', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await tapQa(tester, 'auth.login.to_register');
      await enterQa(tester, 'auth.register.pseudonym', pseudonym);
      await enterQa(tester, 'auth.register.password', qaPassword);
      await enterQa(tester, 'auth.register.note', 'Bénévole fictif');
      await revealQa(tester, 'auth.register.card.camera');
      await tapQa(tester, 'auth.register.card.camera');
      await revealQa(tester, 'auth.register.card.preview');
      await setSwitch(tester, 'auth.register.consent', true);
      await setSwitch(tester, 'auth.register.rules', true);
      await tapQa(tester, 'auth.register.submit');
      await waitFor(tester, byQa('auth.recovery_codes.screen'));
      await expectTextIn(tester, 'auth.recovery_codes.card_status', contains('Carte d\'adhérent envoyée'));
      expect(await enabled(tester, 'auth.recovery_codes.continue'), isFalse);
      await setSwitch(tester, 'auth.recovery_codes.confirm', true);
      expect(await enabled(tester, 'auth.recovery_codes.continue'), isTrue);
    });

    await qaStep(tester, 'P28.02', 'Écran d\'attente, carte envoyée', () async {
      await tapQa(tester, 'auth.recovery_codes.continue');
      await waitFor(tester, byQa('pending.status'));
      await expectTextIn(tester, 'pending.status', contains('attend la validation d\'un administrateur'));
      await expectTextIn(tester, 'pending.card.status', contains('envoyée'));
      await expectAbsent(tester, 'shell.nav.map');
      await expectTextIn(tester, 'pending.members_data', contains('statistiques'));
    });

    await qaStep(tester, 'P28.03', 'L\'administrateur voit le bandeau de validation', () async {
      await logoutViaSettings(tester);
      await loginAs(tester, 'admin_dan');
      await waitFor(tester, byQa('shell.admin_pending_banner'));
      await expectTextIn(tester, 'shell.admin_pending_banner', matches(RegExp(r'\d+ comptes? en attente')));
      await logoutViaSettings(tester);
    });

    await qaStep(tester, 'P28.04', 'Saisir en attendant : badge 1', () async {
      await loginFromLoginScreen(tester, pseudonym);
      await waitFor(tester, byQa('pending.status'));
      final before = await localObservationIds(tester);
      await tapQa(tester, 'pending.capture');
      await waitFor(tester, byQa('capture.screen'));
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      await newObservationId(tester, before);
      await expectPending(tester, 1);
    });

    await qaStep(tester, 'P28.05', 'API : compte en attente', () async {
      final api = QaApi();
      await api.login(tester, pseudonym);
      for (final (method, path) in [
        ('GET', '/api/v1/observations'),
        ('POST', '/api/v1/sync/push'),
        ('GET', '/api/v1/sectors'),
        ('GET', '/api/v1/stats/summary'),
        ('GET', '/api/v1/exports/observations.csv'),
      ]) {
        final (status, body) = await api.raw(tester, method, path, json: method == 'POST' ? <String, dynamic>{} : null);
        expect(status, 403, reason: '$method $path');
        expect((body as Map)['code'], 'account_pending');
      }
    });

    await qaStep(tester, 'P28.06', 'Validation par l\'administrateur puis rafraîchissement', () async {
      await approveAccount(tester, pseudonym);
      await tapQa(tester, 'pending.refresh');
      await waitFor(tester, byQa('shell.nav.map'));
      await expectPending(tester, 0, timeout: const Duration(seconds: 15));
      final api = QaApi();
      await api.login(tester, pseudonym);
      final mine = await api.get(tester, '/api/v1/observations?mine=true') as Map<String, dynamic>;
      expect((mine['items'] as List), isNotEmpty);
    });

    await qaStep(tester, 'P28.07', 'Compte refusé', () async {
      await tapQa(tester, 'shell.nav.settings');
      await waitFor(tester, byQa('settings.logout'));
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'obs_refuse');
      await waitFor(tester, byQa('account.blocked.screen'));
      expect(byQa('auth.error'), findsOneWidget, reason: 'l\'écran de connexion qui sort ne répète pas le refus');
      await expectTextIn(tester, 'auth.error', contains('Compte refusé : Compte de test refusé'));
      await tapQa(tester, 'account.blocked.logout');
      await waitFor(tester, byQa('auth.login.screen'));
    });

    await qaStep(tester, 'P28.08', 'Compte suspendu', () async {
      await loginFromLoginScreen(tester, 'obs_suspendu');
      await waitFor(tester, byQa('account.blocked.screen'));
      expect(find.descendant(of: byQa('account.blocked.screen'), matching: find.textContaining('Compte suspendu')), findsWidgets);
    });
    qaFinish();
  });
}
