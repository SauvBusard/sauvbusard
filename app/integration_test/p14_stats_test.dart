import 'dart:io';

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
    await loginAs(tester, 'alice@example.test');

    await qaStep(tester, 'P14.01', 'Onglet Stats : année 2026, valeurs nationales', () async {
      await tapQa(tester, 'shell.nav.stats');
      await waitFor(tester, byQa('stats.screen'));
      await expectTextIn(tester, 'stats.filter.year', contains('2026'));
      await expectTiles(tester, (summary['y2026'] as Map<String, dynamic>)['totals'] as Map<String, dynamic>);
    });

    await qaStep(tester, 'P14.02', 'Zone : département 54', () async {
      await chooseOption(tester, 'stats.filter.area', 'stats.filter.area.option.54');
      await expectTiles(tester, ((summary['y2026.d54'] as Map<String, dynamic>)['totals']) as Map<String, dynamic>);
    });

    await qaStep(tester, 'P14.03', 'Espèce : Busard Saint-Martin', () async {
      await chooseOption(tester, 'stats.filter.species', 'stats.filter.species.option.cyaneus');
      await expectTiles(tester, ((summary['y2026.d54.cyaneus'] as Map<String, dynamic>)['totals']) as Map<String, dynamic>);
    });

    await qaStep(tester, 'P14.04', 'Six graphes titrés', () async {
      const charts = {
        'phenology': 'Phénologie',
        'areas': 'Zones',
        'habitats': 'Cultures',
        'protections': 'Protections',
        'years': 'Années',
        'effort': 'Effort',
      };
      for (final entry in charts.entries) {
        await revealQa(tester, 'stats.chart.${entry.key}');
        expect(find.textContaining(entry.value), findsWidgets, reason: entry.key);
      }
    });

    await qaStep(tester, 'P14.05', 'Exporter la phénologie en PNG', () async {
      await tapQa(tester, 'stats.export_png.phenology');
      await waitFor(tester, byQa('share.done'));
      await expectTextIn(tester, 'share.done', contains('.png'));
      final name = RegExp(r'[\w.-]+\.png').firstMatch(textIn(tester, 'share.done'))!.group(0)!;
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
    qaFinish();
  });
}
