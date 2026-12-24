import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/harness.dart';
import 'support/qa_step.dart';

num? numberIn(String text) {
  final m = RegExp(r'\d+(?:[.,]\d+)?').firstMatch(text);
  return m == null ? null : num.parse(m.group(0)!.replaceAll(',', '.'));
}

Future<void> expectTiles(WidgetTester tester, Map<String, dynamic> totals) async {
  for (final name in ['pairs_observed', 'nests_success', 'fledged_total', 'success_rate']) {
    final key = 'stats.tile.$name';
    await revealQa(tester, key);
    final expected = totals[name];
    final deadline = DateTime.now().add(qaWait());
    while (true) {
      final text = textIn(tester, key);
      final actual = numberIn(text);
      final ok = name == 'success_rate'
          ? (expected == null ? actual == null : actual != null && (actual - (expected as num) * 100).abs() < 0.11)
          : actual == expected;
      if (ok) break;
      if (DateTime.now().isAfter(deadline)) {
        fail('$key : « $text » au lieu de $expected');
      }
      await tester.pump(const Duration(milliseconds: 150));
    }
  }
}

void main() {
  initBinding();

  testWidgets('P14 Statistiques et export PNG', (tester) async {
    final summary = loadExpected()['summary'] as Map<String, dynamic>;
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P14.01', 'Onglet Stats : année 2026, valeurs nationales', () async {
      await tapQa(tester, 'shell.nav.stats');
      await waitFor(tester, byQa('stats.screen'));
      await expectTextIn(tester, 'stats.filter.year', contains('2026'));
      await expectTiles(tester, (summary['y2026'] as Map<String, dynamic>)['totals'] as Map<String, dynamic>);
    });

    await qaStep(tester, 'P14.02', 'Zone : département 54', () async {
      await chooseOption(tester, 'stats.filter.area', '54', viaSheet: true);
      await expectTiles(tester, ((summary['y2026.d54'] as Map<String, dynamic>)['totals']) as Map<String, dynamic>);
    });

    await qaStep(tester, 'P14.03', 'Espèce : Busard Saint-Martin', () async {
      await chooseOption(tester, 'stats.filter.species', 'cyaneus', viaSheet: true);
      await expectTiles(tester, ((summary['y2026.d54.cyaneus'] as Map<String, dynamic>)['totals']) as Map<String, dynamic>);
    });

    await qaStep(tester, 'P14.04', 'Sept graphes titrés', () async {
      const charts = {
        'phenology': 'Phénologie',
        'areas': 'Zones',
        'species': 'Espèce',
        'habitats': 'Types de culture',
        'protections': 'Protections',
        'years': 'Années',
        'effort': 'Effort',
      };
      for (final entry in charts.entries) {
        if (entry.key == 'species') continue;
        await revealQa(tester, 'stats.chart.${entry.key}');
        expect(
          find.descendant(of: byQa('stats.chart.${entry.key}'), matching: find.textContaining(entry.value)),
          findsWidgets,
          reason: entry.key,
        );
      }
      await expectAbsent(tester, 'stats.chart.species');
    });

    await qaStep(tester, 'P14.04b', 'Données d\'un graphe en tableau', () async {
      await revealQa(tester, 'stats.chart.phenology');
      await revealQa(tester, 'stats.data.phenology');
      await tapQa(tester, 'stats.data.phenology');
      await waitFor(tester, byQa('stats.data_sheet.phenology'));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await waitGone(tester, byQa('stats.data_sheet.phenology'));
    });

    await qaStep(tester, 'P14.05', 'Exporter la phénologie en PNG', () async {
      await tapQa(tester, 'stats.export_png.phenology');
      await waitFor(tester, byQa('file.saved'));
      await expectTextIn(tester, 'file.saved', contains('.png'));
      final name = RegExp(r'[\w.-]+\.png').firstMatch(textIn(tester, 'file.saved'))!.group(0)!;
      final file = await waitSharedFile(tester, name);
      final image = img.decodePng(file.readAsBytesSync())!;
      expect(image.width, greaterThan(200));
      expect(image.height, greaterThan(100));
      final colours = <int>{};
      for (final p in image) {
        colours.add((p.r.toInt() << 16) | (p.g.toInt() << 8) | p.b.toInt());
        if (colours.length > 12) break;
      }
      expect(colours.length, greaterThan(12), reason: 'image sans contenu');
      expect(Directory(sharedFilesDir()).existsSync(), isTrue);
    });

    await qaStep(tester, 'P14.06', 'Hors ligne : Stats en cache', () async {
      await setOnline(tester, false);
      await tapQa(tester, 'shell.nav.map');
      await tapQa(tester, 'shell.nav.stats');
      await waitFor(tester, byQa('stats.cache_notice'));
      await expectTextIn(tester, 'stats.cache_notice', contains('Statistiques en cache'));
    });

    await qaStep(tester, 'P14.07', 'Après déconnexion, plus aucune statistique en cache', () async {
      await setOnline(tester, true);
      await logoutViaSettings(tester);
      await loginAs(tester, 'obs_alice');
      await setOnline(tester, false);
      await tapQa(tester, 'shell.nav.stats');
      await waitFor(tester, byQa('stats.load_error'));
      await expectAbsent(tester, 'stats.cache_notice');
      await expectAbsent(tester, 'stats.tile.pairs_observed');
      await setOnline(tester, true);
    });

    await qaStep(tester, 'P14.08', 'API : statistiques refusées sans compte', () async {
      final (status, body) = await QaApi().raw(tester, 'GET', '/api/v1/stats/summary', authenticated: false);
      expect(status, 401);
      expect((body as Map)['code'], 'unauthorized');
    });
    qaFinish();
  });
}
