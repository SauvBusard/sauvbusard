import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> openHistory(WidgetTester tester, String id) async {
  await tapQa(tester, 'shell.nav.mine');
  await tapQa(tester, 'mine.item.$id');
  await waitFor(tester, byQa('obs_detail.screen'));
  await tapQa(tester, 'history.open');
  await waitFor(tester, byQa('history.screen'));
}

Future<void> leaveHistory(WidgetTester tester) async {
  await goBack(tester);
  await waitFor(tester, byQa('obs_detail.screen'));
}

void main() {
  initBinding();

  testWidgets('P66 Historique en lecture', (tester) async {
    final ids = loadIds();
    final mine = ids['OBS_ALICE_1']!;
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final api = QaApi();
    await api.login(tester, 'obs_alice');
    late int before;

    await qaStep(tester, 'P66.01', 'Ouvrir l\'historique de OBS_ALICE_1', () async {
      before = (await observationOnServer(tester, api, mine))['count'] as int;
      await openHistory(tester, mine);
      await waitFor(tester, byQaPrefix('history.item.'));
      await expectTextIn(tester, 'history.screen', contains('obs_alice'));
      expect(find.textContaining('Revenir'), findsNothing);
      expect(find.textContaining('Restaurer'), findsNothing);
    });

    await qaStep(tester, 'P66.02', 'Modifier l\'effectif puis rouvrir l\'historique', () async {
      final after = before + 2;
      await leaveHistory(tester);
      await tapQa(tester, 'obs_detail.edit');
      await waitFor(tester, byQa('capture.screen'));
      await enterQa(tester, 'capture.count', '$after');
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectPending(tester, 0);
      await tapQa(tester, 'history.open');
      await waitFor(tester, byQa('history.screen'));
      await expectTextIn(tester, 'history.screen', contains('Effectif : $before → $after'));
      await expectTextIn(tester, 'history.screen', contains("via l'app"));
    });

    await qaStep(tester, 'P66.03', 'Réseau coupé puis rétabli', () async {
      await leaveHistory(tester);
      await setOnline(tester, false);
      await tapQa(tester, 'history.open');
      await waitFor(tester, byQa('history.offline'));
      await expectTextIn(tester, 'history.offline', contains('Historique disponible en ligne seulement.'));
      await setOnline(tester, true);
      await tapQa(tester, 'history.retry');
      await waitFor(tester, byQa('history.screen'));
      await waitGone(tester, byQa('history.offline'));
      await waitFor(tester, byQaPrefix('history.item.'));
    });
    qaFinish();
  });
}
