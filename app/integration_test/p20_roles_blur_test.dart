import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P20 Rôles et floutage', (tester) async {
    final ids = loadIds();
    final dataset = jsonDecode(File('${Directory.current.path}/../qa/seed/dataset.json').readAsStringSync()) as Map<String, dynamic>;
    final nests = (dataset['nests'] as List).cast<Map<String, dynamic>>();
    final bruno = nests.firstWhere((n) => n['id'] == ids['NEST_BRUNO']);
    final outside = nests.firstWhere(
      (n) => n['id'] != ids['NEST_BRUNO'] && (n['lat'] as num) < 48.8 && n['author_id'] != ids['USER_ALICE'],
    );
    final brunoPoint = LatLng((bruno['lat'] as num).toDouble(), (bruno['lon'] as num).toDouble());

    await launchApp(tester);
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P20.01', 'Alice : NEST_BRUNO sur la carte', () async {
      final seen = await pointOnServer(tester, 'obs_alice', '/api/v1/nests/${ids['NEST_BRUNO']}');
      await selectMarkerOnMap(tester, ids['NEST_BRUNO']!, seen, zoom: 16);
      await expectTextIn(tester, 'map.popup', contains('floutée'));
    });

    await qaStep(tester, 'P20.02', 'Alice : la fiche', () async {
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('nest_detail.screen'));
      await expectTextIn(tester, 'nest_detail.precision', contains('floutée'));
      await expectAbsent(tester, 'nest_detail.national_code');
      await expectAbsent(tester, 'nest_detail.farmer_contact');
      await expectAbsent(tester, 'nest_detail.edit');
      await expectAbsent(tester, 'nest_detail.transition.failed');
    });

    await qaStep(tester, 'P20.03', 'coord_chloe ouvre NEST_BRUNO', () async {
      await goBack(tester);
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'coord_chloe');
      await waitFor(tester, byQa('shell.nav.map'));
      await selectMarkerOnMap(tester, ids['NEST_BRUNO']!, brunoPoint, zoom: 16);
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('nest_detail.screen'));
      await expectTextIn(tester, 'nest_detail.precision', contains('exacte'));
      await expectTextIn(tester, 'nest_detail.farmer_contact', contains('Agriculteur Fictif'));
      await revealQa(tester, 'nest_detail.transition.failed');
    });

    await qaStep(tester, 'P20.04', 'Chloé ouvre un nid hors secteur', () async {
      await goBack(tester);
      final seen = await pointOnServer(tester, 'coord_chloe', '/api/v1/nests/${outside['id']}');
      await selectMarkerOnMap(tester, outside['id'] as String, seen, zoom: 16);
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('nest_detail.screen'));
      await expectTextIn(tester, 'nest_detail.precision', contains('floutée'));
    });

    await qaStep(tester, 'P20.05', 'admin_dan : journal d\'accès', () async {
      await goBack(tester);
      await logoutViaSettings(tester);
      await loginAs(tester, 'admin_dan');
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.audit');
      await waitFor(tester, byQa('audit.item.0'));
      final api = await adminApi(tester);
      final page = await api.get(tester, '/api/v1/admin/audit?entity_type=nest&entity_id=${ids['NEST_BRUNO']}&limit=100') as Map<String, dynamic>;
      expect(page['items'].toString(), contains('coord_chloe'));
    });

    await qaStep(tester, 'P20.06', 'Alice : export exact refusé', () async {
      final api = QaApi();
      await api.login(tester, 'obs_alice');
      try {
        await api.get(tester, '/api/v1/exports/nests.csv?exact=true');
        fail('export exact accordé à un observateur');
      } on TestFailure catch (e) {
        expect(e.message, contains('403'));
      }
    });
    qaFinish();
  });
}
