import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const _xlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

void main() {
  initBinding();

  testWidgets('P64 Export au format national (Excel)', (tester) async {
    final ids = loadIds();
    final sector = ids['SECTOR_NORD']!;
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P64.01', 'Observateur : pas d’export national dans Statistiques', () async {
      await tapQa(tester, 'shell.nav.stats');
      await revealQa(tester, 'stats.exports.notice');
      expect(byQa('stats.export_national'), findsNothing);
      final api = QaApi();
      await api.login(tester, 'obs_alice');
      final (status, body) = await api.raw(tester, 'GET', '/api/v1/exports/nests.xlsx?season=2026&scope=all');
      expect(status, 403);
      expect((body as Map)['code'], 'national_export_forbidden');
    });

    await qaStep(tester, 'P64.02', 'N° d’intervenant national dans le profil', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.edit_profile');
      await waitFor(tester, byQa('settings.edit_profile.screen'));
      expect(fieldValue(tester, 'settings.edit_profile.national_volunteer_id'), '9001');
      await enterQa(tester, 'settings.edit_profile.national_volunteer_id', 'x43-21');
      expect(fieldValue(tester, 'settings.edit_profile.national_volunteer_id'), '4321');
      await tapQa(tester, 'settings.edit_profile.save');
      await waitFor(tester, find.text('Profil mis à jour'));
      final api = QaApi();
      await api.login(tester, 'obs_alice');
      expect((await api.get(tester, '/api/v1/me') as Map)['national_volunteer_id'], '4321');
      final (status, _) = await api.raw(tester, 'PATCH', '/api/v1/me', json: {'national_volunteer_id': '9001'});
      expect(status, 200);
    });

    await logoutViaSettings(tester);
    await loginAs(tester, 'gest_emma');

    await qaStep(tester, 'P64.03', 'Manageur de données : Statistiques › Télécharger les données › classeur national', () async {
      await tapQa(tester, 'shell.nav.stats');
      await revealQa(tester, 'stats.export_national');
      await tapQa(tester, 'stats.export_national');
      await waitFor(tester, byQa('nests.national_export.sheet'));
      expect(fieldValue(tester, 'nests.national_export.season'), '2026');
    });

    await qaStep(tester, 'P64.04', 'Exporter son secteur et partager le classeur', () async {
      final previous = File('${sharedFilesDir()}/nids_2026.xlsx');
      if (previous.existsSync()) previous.deleteSync();
      await tapQa(tester, 'nests.national_export.scope.sector');
      await waitFor(tester, byQa('nests.national_export.sector.$sector'));
      await tapQa(tester, 'nests.national_export.sector.$sector');
      await tapQa(tester, 'nests.national_export.submit');
      await waitFor(tester, byQa('share.done'));
      await expectTextIn(tester, 'share.done', contains('nids_2026.xlsx'));
      expect(fileSharer(tester).shared, contains('nids_2026.xlsx'));
      final file = await waitSharedFile(tester, 'nids_2026.xlsx');
      final bytes = file.readAsBytesSync();
      expect(bytes.sublist(0, 2), [0x50, 0x4B]);
      expect(byQa('nests.national_export.sheet'), findsNothing);
    });

    await qaStep(tester, 'P64.05', 'API : type et nom du fichier', () async {
      final api = QaApi();
      await api.login(tester, 'gest_emma');
      final response = await api.send(tester, 'GET', '/api/v1/exports/nests.xlsx?season=2026&scope=sector&sector_id=$sector');
      expect(response.status, 200);
      expect(response.headers['content-type'], startsWith(_xlsx));
      expect(response.headers['content-disposition'], contains('nids_2026.xlsx'));
      expect(response.bytes.sublist(0, 2), [0x50, 0x4B]);
    });

    await qaStep(tester, 'P64.06', 'Saison sans nid', () async {
      final before = fileSharer(tester).shared.length;
      await waitToastGone(tester);
      await revealQa(tester, 'stats.export_national');
      await tapQa(tester, 'stats.export_national');
      await waitFor(tester, byQa('nests.national_export.sheet'));
      await enterQa(tester, 'nests.national_export.season', '1999');
      await tapQa(tester, 'nests.national_export.submit');
      await expectTextIn(tester, 'nests.national_export.error', contains('Aucun nid pour ces critères.'));
      expect(fileSharer(tester).shared.length, before);
    });

    await qaStep(tester, 'P64.07', 'Hors ligne', () async {
      await setOnline(tester, false);
      await waitFor(tester, byQa('nests.national_export.offline'));
      await expectTextIn(tester, 'nests.national_export.offline', contains('en ligne seulement'));
      expect(await enabled(tester, 'nests.national_export.submit'), isFalse);
      await setOnline(tester, true);
    });
    qaFinish();
  });
}
