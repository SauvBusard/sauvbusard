import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P04 Valeurs par défaut et derniers choix', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');
    final api = QaApi();
    await api.login(tester, 'alice@example.test');

    await qaStep(tester, 'P04.01', 'Nouvelle saisie sans rien toucher', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.species', contains('Busard indéterminé'));
      await expectTextIn(tester, 'capture.sex', contains('Indéterminé'));
      await expectTextIn(tester, 'capture.behaviour', startsWith('1 '));
      await expectTextIn(tester, 'capture.tag_status', contains('Non défini'));
      await revealQa(tester, 'capture.melanistic');
      expect(fieldValue(tester, 'capture.count'), '1');
      expect(switchValue(tester, 'capture.melanistic'), isFalse);
    });

    await qaStep(tester, 'P04.02', 'Enregistrer', () async {
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
    });

    await qaStep(tester, 'P04.03', 'Marquage Lu, saisie X1, puis Non', () async {
      final before = await localObservationIds(tester);
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await chooseOption(tester, 'capture.tag_status', 'capture.tag_status.option.read');
      await enterQa(tester, 'capture.wing_tag_code', 'X1');
      expect(fieldValue(tester, 'capture.wing_tag_code'), 'X1');
      await chooseOption(tester, 'capture.tag_status', 'capture.tag_status.option.no');
      await tester.pump(const Duration(milliseconds: 200));
      expect(byQa('capture.wing_tag_code'), findsNothing);
      expect(byQa('capture.ring_number'), findsNothing);
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      final id = await newObservationId(tester, before);
      final server = await observationOnServer(tester, api, id);
      expect(server['wing_tag_code'], isNull);
    });

    await qaStep(tester, 'P04.04', 'Dernier choix d\'espèce mémorisé', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await chooseOption(tester, 'capture.species', 'capture.species.option.cyaneus');
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.species', contains('Busard Saint-Martin'));
      await goBack(tester);
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P04.05', 'Désactiver « Mémoriser mes derniers choix »', () async {
      await tapQa(tester, 'shell.nav.settings');
      await waitFor(tester, byQa('settings.remember_last'));
      await setSwitch(tester, 'settings.remember_last', false);
      expect(switchValue(tester, 'settings.remember_last'), isFalse);
      await tapQa(tester, 'shell.nav.map');
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.species', contains('Busard indéterminé'));
    });
    qaFinish();
  });
}
