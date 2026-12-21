import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P18 Export RGPD', (tester) async {
    final ids = loadIds();
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');

    await qaStep(tester, 'P18.01', 'Télécharger mes données', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.export_data');
      await waitFor(tester, byQa('share.done'));
      await expectTextIn(tester, 'share.done', contains('sauvbusard-export.json'));
    });

    await qaStep(tester, 'P18.02', 'Lire le JSON', () async {
      final file = await waitSharedFile(tester, 'sauvbusard-export.json');
      final text = file.readAsStringSync();
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect((json['user'] as Map)['email'], 'alice@example.test');
      expect(json['consents'] as List, isNotEmpty);
      final observations = json['observations'] as List;
      expect(observations.length, greaterThanOrEqualTo(6));
      expect(observations.map((o) => (o as Map)['id']), contains(ids['OBS_ALICE_1']));
      expect(json['votes'], isA<List>());
      for (final o in observations) {
        expect((o as Map)['author_id'], ids['USER_ALICE']);
      }
      for (final other in ['bruno', 'chloe', 'dan', 'novice', 'ancien', 'partant']) {
        expect(text, isNot(contains('$other@example.test')));
      }
    });
    qaFinish();
  });
}
