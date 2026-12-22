import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const observationsHeader = [
  'obs_id', 'observed_on', 'year', 'iso_week', 'species', 'sex', 'breeding_index',
  'tag_status', 'wing_tag_code', 'ring_number', 'melanistic', 'count', 'lat', 'lon',
  'location_precision', 'region_code', 'departement_code', 'sector_id', 'nest_id',
  'observer_pid', 'votes_up', 'votes_down', 'score', 'photo_count',
];

const nestsHeader = [
  'nest_id', 'season_year', 'species', 'sheet_type', 'nest_type', 'status', 'lat', 'lon',
  'region_code', 'departement_code', 'sector_id', 'pair_found_on', 'nest_found_on',
  'first_visit_on', 'laying_estimated_on', 'fledging_on', 'harvest_on', 'harvest_precision',
  'brood_stage_first_visit', 'drone_used', 'drone_flights', 'eggs_count', 'laying_code',
  'eggs_unhatched', 'chicks_max', 'chicks_dead_in_nest', 'chicks_missing', 'chicks_ringed',
  'fledged_before_harvest', 'fledged_after_harvest', 'fledged_total', 'fledged_ringed',
  'dead_after_fledging', 'habitat', 'protection_method', 'stakes', 'protection_installed_on',
  'protection_removed_on', 'protection_moves_count', 'protection_moves_total_m',
  'male_identity', 'male_tag_code', 'male_ring', 'male_melanistic', 'female_identity',
  'female_tag_code', 'female_ring', 'female_melanistic', 'farmer_agreement', 'observer_pid',
];

void main() {
  initBinding();

  testWidgets('P15 Export CSV', (tester) async {
    final ids = loadIds();
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P15.01', 'Télécharger les observations (CSV)', () async {
      await tapQa(tester, 'shell.nav.stats');
      await waitFor(tester, byQa('stats.screen'));
      await revealQa(tester, 'stats.exports.notice');
      await expectTextIn(tester, 'stats.exports.notice', contains('ne partagez pas les positions des nids'));
      await tapQa(tester, 'stats.export_csv.observations');
      await waitFor(tester, byQa('share.done'));
      await expectTextIn(tester, 'share.done', contains('observations.csv'));
    });

    await qaStep(tester, 'P15.02', 'Lire le fichier', () async {
      final file = await waitSharedFile(tester, 'observations.csv');
      final text = file.readAsStringSync();
      final rows = parseCsv(text);
      expect(rows.first, observationsHeader);
      final body = rows.skip(1).toList();
      expect(body, isNotEmpty);
      expect(text, isNot(contains('@')));
      final bodyText = text.substring(text.indexOf('\n'));
      expect(bodyText, isNot(matches(RegExp(r'(obs|coord|admin)_[a-z]'))));
      final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
      final idx = {for (var i = 0; i < observationsHeader.length; i++) observationsHeader[i]: i};
      for (final row in body) {
        expect(row[idx['observed_on']!], matches(date));
        final sensitive = int.parse(row[idx['breeding_index']!]) >= 3;
        if (sensitive) expect(row[idx['location_precision']!], 'blurred');
      }
      final sensible = body.firstWhere((r) => r[0] == ids['OBS_BRUNO_SENSIBLE']);
      expect(sensible[idx['location_precision']!], 'blurred');
      expect(double.parse(sensible[idx['lat']!]), isNot(48.7122));
      expect(double.parse(sensible[idx['lon']!]), isNot(5.9433));
    });

    await qaStep(tester, 'P15.03', 'Bordereau des nids (CSV)', () async {
      await tapQa(tester, 'stats.export_csv.nests');
      await expectTextIn(tester, 'share.done', contains('nests.csv'));
      final file = await waitSharedFile(tester, 'nests.csv');
      final text = file.readAsStringSync();
      final rows = parseCsv(text);
      expect(rows.first, nestsHeader);
      expect(rows.first.where((c) => c.contains('farmer') && c != 'farmer_agreement'), isEmpty);
      expect(text, isNot(contains('Agriculteur Fictif')));
    });

    await qaStep(tester, 'P15.04', 'API : exports refusés sans compte', () async {
      for (final path in ['observations.csv', 'observations.geojson', 'nests.csv']) {
        final (status, body) = await QaApi().raw(tester, 'GET', '/api/v1/exports/$path', authenticated: false);
        expect(status, 401, reason: path);
        expect((body as Map)['code'], 'unauthorized', reason: path);
      }
    });
    qaFinish();
  });
}
