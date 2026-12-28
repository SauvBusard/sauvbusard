import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const _territory = 'Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges';
const _territoryShown = 'Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges';

({double lat, double lon}) _coords(WidgetTester tester) {
  final parts = textIn(tester, 'location_picker.coords').split(',').map((e) => double.parse(e.trim())).toList();
  return (lat: parts[0], lon: parts[1]);
}

void main() {
  initBinding();

  testWidgets('P81 Territoire suivi', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final alice = QaApi();
    await alice.login(tester, 'obs_alice');

    await qaStep(tester, 'P81.01', 'Le serveur annonce 54, 55 et 88', () async {
      final (_, reference) = await alice.raw(tester, 'GET', '/api/v1/reference');
      final territory = (reference as Map<String, dynamic>)['territory'] as Map<String, dynamic>;
      expect(territory['departements'], ['54', '55', '88']);
      expect(territory['label_fr'], 'Meurthe-et-Moselle, Meuse, Vosges');
    });

    await qaStep(tester, 'P81.02', 'Le serveur refuse une observation hors territoire', () async {
      final now = DateTime.now().toUtc().subtract(const Duration(minutes: 10)).toIso8601String();
      final (status, body) = await alice.raw(tester, 'POST', '/api/v1/observations', json: {
        'id': uuid4(),
        'created_at': now,
        'updated_at': now,
        'observed_at': now,
        'lat': 48.8566,
        'lon': 2.3522,
        'location_source': 'map',
        'species': 'pygargus',
        'sex': 'unknown',
        'breeding_index': 1,
        'tag_status': 'undefined',
        'melanistic': false,
        'count': 1,
        'notes': '',
      });
      expect(status, 422);
      expect((body as Map<String, dynamic>)['code'], 'outside_territory');
      expect(body['detail'], _territory);
    });

    await qaStep(tester, 'P81.03', 'Un point dans la Moselle déclenche l\'avertissement avant l\'enregistrement', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      expect(byQa('territory.outside'), findsNothing);
      await tapQa(tester, 'capture.location.edit_on_map');
      await waitFor(tester, byQa('location_picker.map'));
      const target = (lat: 49.058, lon: 5.992);
      var c = _coords(tester);
      await tester.drag(byQa('location_picker.map'), const Offset(-200, 0));
      await tester.pump(const Duration(milliseconds: 300));
      var n = _coords(tester);
      final perPxLon = (n.lon - c.lon) / 200;
      await tester.drag(byQa('location_picker.map'), const Offset(0, 200));
      await tester.pump(const Duration(milliseconds: 300));
      final perPxLat = (_coords(tester).lat - n.lat) / 200;
      for (var i = 0; i < 400; i++) {
        c = _coords(tester);
        if ((target.lat - c.lat).abs() < 0.0015 && (target.lon - c.lon).abs() < 0.0015) break;
        final dx = (-(target.lon - c.lon) / perPxLon).clamp(-250.0, 250.0);
        final dy = ((target.lat - c.lat) / perPxLat).clamp(-250.0, 250.0);
        await tester.drag(byQa('location_picker.map'), Offset(dx, dy));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tapQa(tester, 'location_picker.confirm');
      await waitFor(tester, byQa('capture.screen'));
      await waitFor(tester, byQa('territory.outside'));
      await expectTextIn(tester, 'territory.outside', contains(_territoryShown));
    });

    await qaStep(tester, 'P81.04', 'Revenir sur la position retire l\'avertissement', () async {
      await tapQa(tester, 'capture.location.retry');
      await waitGone(tester, byQa('territory.outside'));
    });

    await qaStep(tester, 'P81.05', 'La fiche nid ne propose que les communes du territoire', () async {
      await tapQa(tester, 'capture.close');
      await tapQa(tester, 'shell.nav.nests');
      await tapQa(tester, 'nests.new');
      await waitFor(tester, byQa('nest_form.commune'));
      await tapQa(tester, 'nest_form.commune');
      await enterQa(tester, 'nest_form.commune.search', 'metz');
      expect(byQa('nest_form.commune.option.57463'), findsNothing);
      await enterQa(tester, 'nest_form.commune.search', 'toul');
      await waitFor(tester, byQa('nest_form.commune.option.54528'));
    });

    await qaStep(tester, 'P81.06', 'Le filtre Département des stats ne liste que le territoire', () async {
      for (var i = 0; i < 3 && byQa('shell.nav.stats').evaluate().isEmpty; i++) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await tapQa(tester, 'shell.nav.stats');
      await waitFor(tester, byQa('stats.screen'));
      await tapQa(tester, 'stats.filter.area');
      for (final code in ['54', '55', '88']) {
        await waitFor(tester, byQa('stats.filter.area.option.$code'));
      }
      expect(byQa('stats.filter.area.option.57'), findsNothing);
      expect(byQa('stats.filter.area.option.75'), findsNothing);
    });
  });
}
