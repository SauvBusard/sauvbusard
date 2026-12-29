import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P20 Rôles et positions exactes', (tester) async {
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
      await selectMarkerOnMap(tester, ids['NEST_BRUNO']!, brunoPoint, zoom: 16);
      expect(textIn(tester, 'map.popup'), isNot(contains('exacte')));
    });

    await qaStep(tester, 'P20.02', 'Alice : la fiche', () async {
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('nest_detail.screen'));
      await expectTextIn(tester, 'nest_detail.precision', contains('exacte'));
      expect(find.text('B-01 · Lieu fictif Bruno'), findsOneWidget);
      await expectTextIn(tester, 'nest_detail.info', contains('54395'));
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
      await revealQa(tester, 'nest_detail.transition.failed_protected');
    });

    await qaStep(tester, 'P20.04', 'Chloé ouvre un nid hors secteur', () async {
      await goBack(tester);
      final seen = await pointOnServer(tester, 'coord_chloe', '/api/v1/nests/${outside['id']}');
      await selectMarkerOnMap(tester, outside['id'] as String, seen, zoom: 16);
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('nest_detail.screen'));
      await expectTextIn(tester, 'nest_detail.precision', contains('exacte'));
      await expectAbsent(tester, 'nest_detail.farmer_contact');
    });

    await qaStep(tester, 'P20.05', 'Alice : bordereau exact accordé, sans contact agriculteur', () async {
      final api = QaApi();
      await api.login(tester, 'obs_alice');
      final (status, body) = await api.raw(tester, 'GET', '/api/v1/exports/nests.csv?exact=true');
      expect(status, 403);
      expect((body as Map)['code'], 'grade_insufficient');
      final response = await api.send(tester, 'GET', '/api/v1/exports/nests.csv?exact=true&nest_id=${ids['NEST_BRUNO']}');
      expect(response.status, 200);
      final text = utf8.decode(response.bytes);
      expect(text, contains('Lieu fictif Bruno'));
      expect(text, isNot(contains('Agriculteur Fictif')));
    });
    qaFinish();
  });
}
