import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P06 Hors ligne puis synchronisation', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final api = QaApi();
    await api.login(tester, 'obs_alice');
    late String first;
    late String second;

    await qaStep(tester, 'P06.01', 'Couper le réseau', () async {
      await expectTextIn(tester, 'map.count', matches(RegExp(r'\d{3}')));
      await setOnline(tester, false);
      await expectTextIn(tester, 'shell.offline_banner', contains('Hors ligne'));
      expect(find.text('Hors ligne – vos saisies seront envoyées plus tard'), findsNothing);
    });

    await qaStep(tester, 'P06.02', 'Créer 2 observations', () async {
      first = await quickCapture(tester);
      second = await quickCapture(tester);
      await expectPending(tester, 2);
    });

    await qaStep(tester, 'P06.03', 'Supprimer la 2e observation', () async {
      await tapQa(tester, 'shell.nav.mine');
      await tapQa(tester, 'mine.item.$second');
      await waitFor(tester, byQa('obs_detail.screen'));
      await tapQa(tester, 'obs_detail.delete');
      await tapQa(tester, 'obs_detail.delete.confirm');
      await waitGone(tester, byQa('mine.item.$second'));
      await revealQa(tester, 'mine.item.$first');
      expect(pendingCount(tester), greaterThanOrEqualTo(1));
      await expectTextIn(tester, 'mine.unsent_banner', contains('pas encore envoyée'));
      await expectTextIn(tester, 'mine.item.$first', contains("En attente d'envoi"));
    });

    await qaStep(tester, 'P06.04', 'Carte communautaire en cache', () async {
      await tapQa(tester, 'shell.nav.stats');
      await tapQa(tester, 'shell.nav.map');
      await expectTextIn(tester, 'map.cache_notice', contains('Données du'));
    });

    await qaStep(tester, 'P06.05', 'Rétablir le réseau', () async {
      await setOnline(tester, true);
      await waitGone(tester, byQa('shell.offline_banner'));
      await expectPending(tester, 0, timeout: const Duration(seconds: 15) * (qaWait().inSeconds ~/ 10));
      await waitGone(tester, byQa('mine.unsent_banner'));
    });

    await qaStep(tester, 'P06.06', 'Vérifier via l\'API', () async {
      final stored = await observationOnServer(tester, api, first);
      expect(stored['id'], first);
      try {
        final gone = await api.get(tester, '/api/v1/observations/$second') as Map<String, dynamic>;
        expect(gone['deleted_at'], isNotNull);
      } on TestFailure catch (e) {
        expect(e.message, contains('404'));
      }
    });

    await qaStep(tester, 'P06.07', 'Synchronisation manuelle', () async {
      await tapQa(tester, 'shell.sync_now');
      await expectTextIn(tester, 'sync.status', contains('À jour'));
    });

    await qaStep(tester, 'P06.08', 'Toucher la synchro juste après l\'envoi automatique', () async {
      await tapQa(tester, 'shell.sync_now');
      await tapQa(tester, 'shell.sync_now');
      await expectTextIn(tester, 'sync.status', contains('À jour'));
      expect(find.textContaining('Synchro impossible'), findsNothing);
      expect(pendingCount(tester), 0);
    });
    qaFinish();
  });
}
