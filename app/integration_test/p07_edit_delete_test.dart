import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P07 Modifier puis supprimer sa saisie', (tester) async {
    final ids = loadIds();
    final mine = ids['OBS_ALICE_1']!;
    final bruno = ids['OBS_BRUNO_PUBLIC']!;
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');
    final api = QaApi();
    await api.login(tester, 'alice@example.test');

    await qaStep(tester, 'P07.01', 'Ouvrir OBS_ALICE_1 puis Modifier', () async {
      await tapQa(tester, 'shell.nav.mine');
      await tapQa(tester, 'mine.item.$mine');
      await waitFor(tester, byQa('obs_detail.screen'));
      await tapQa(tester, 'obs_detail.edit');
      await waitFor(tester, byQa('capture.screen'));
      await waitFor(tester, byQa('capture.location.summary'));
      await expectTextIn(tester, 'capture.species', contains('Busard cendré'));
      await expectTextIn(tester, 'capture.sex', contains('Mâle'));
    });

    await qaStep(tester, 'P07.02', 'Busard Saint-Martin, effectif 2, enregistrer', () async {
      await chooseOption(tester, 'capture.species', 'capture.species.option.cyaneus');
      await enterQa(tester, 'capture.count', '2');
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectTextIn(tester, 'obs_detail.screen', contains('Busard Saint-Martin'));
      final deadline = DateTime.now().add(const Duration(seconds: 15));
      while (true) {
        final server = await observationOnServer(tester, api, mine);
        if (server['species'] == 'cyaneus' && server['count'] == 2) break;
        if (DateTime.now().isAfter(deadline)) {
          fail('modification non synchronisée : ${server['species']} ${server['count']}');
        }
        await tester.pump(const Duration(milliseconds: 300));
      }
    });

    await qaStep(tester, 'P07.03', 'Supprimer puis annuler', () async {
      await tapQa(tester, 'obs_detail.delete');
      await tapQa(tester, 'obs_detail.delete.cancel');
      await waitGone(tester, byQa('obs_detail.delete.cancel'));
      await waitFor(tester, byQa('obs_detail.screen'));
      await tapQa(tester, 'shell.nav.mine');
      await waitFor(tester, byQa('mine.item.$mine'));
    });

    await qaStep(tester, 'P07.04', 'Supprimer puis confirmer', () async {
      await tapQa(tester, 'mine.item.$mine');
      await tapQa(tester, 'obs_detail.delete');
      await tapQa(tester, 'obs_detail.delete.confirm');
      await waitGone(tester, byQa('mine.item.$mine'));
      await tapQa(tester, 'shell.nav.map');
      await waitFor(tester, byQa('map.view'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(byQa('map.marker.$mine'), findsNothing);
    });

    await qaStep(tester, 'P07.05', 'OBS_BRUNO_PUBLIC : ni Modifier ni Supprimer', () async {
      await openObservationFromMap(tester, bruno, const LatLng(48.699, 5.905));
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectAbsent(tester, 'obs_detail.edit');
      await expectAbsent(tester, 'obs_detail.delete');
    });
    qaFinish();
  });
}
