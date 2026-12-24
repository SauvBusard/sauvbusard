import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P74 Grades, côté application', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_terrain');

    await qaStep(tester, 'P74.10', 'Profil : grade affiché', () async {
      await tapQa(tester, 'shell.nav.settings');
      await waitFor(tester, byQa('settings.profile.grade'));
      await expectTextIn(tester, 'settings.profile.grade', contains('Votre grade : Observateur'));
      await expectTextIn(tester, 'settings.profile.grade', contains('Application mobile uniquement'));
    });

    await qaStep(tester, 'P74.11', 'Observateur : carte et réglages utilisables', () async {
      await tapQa(tester, 'shell.nav.map');
      await waitFor(tester, byQa('map.count'));
      await tapQa(tester, 'shell.nav.settings');
      await waitFor(tester, byQa('settings.security'));
    });

    await qaStep(tester, 'P74.12', 'Statistiques : exports nationaux réservés aux manageurs', () async {
      await tapQa(tester, 'shell.nav.stats');
      await waitFor(tester, byQa('stats.screen'));
      await revealQa(tester, 'stats.exports.reserved');
      await expectTextIn(tester, 'stats.exports.reserved', contains('réservés aux manageurs de données'));
      await expectAbsent(tester, 'stats.export_csv.observations');
      await expectAbsent(tester, 'stats.export_csv.nests');
    });
    qaFinish();
  });
}
