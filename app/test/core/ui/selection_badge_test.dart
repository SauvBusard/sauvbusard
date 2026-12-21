import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/ui/sb_choice.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'ui_test_support.dart';

Finder qa(String id) => find.byKey(ValueKey<String>(id));

const _sexes = ['Mâle', 'Femelle', 'Couple', 'Indét.'];
const _themes = ['Système', 'Clair', 'Sombre'];
const _species = ['Busard cendré', 'Busard des roseaux', 'Busard Saint-Martin', 'Indéterminé'];

void _expectBadgeClear(WidgetTester tester, Finder option) {
  final badge = find.descendant(of: option, matching: find.byKey(sbSelectedBadgeKey));
  expect(badge, findsOneWidget);
  final box = tester.getRect(badge);
  for (final f in [
    find.descendant(of: option, matching: find.byType(Text)),
    find.descendant(of: option, matching: find.byType(Icon)),
  ]) {
    for (final e in f.evaluate()) {
      final rect = tester.getRect(find.byWidget(e.widget));
      if (e.widget is Icon && rect.size == box.size) continue;
      if (e.widget is Icon && (e.widget as Icon).icon == Icons.check_rounded) continue;
      expect(rect.overlaps(box), isFalse, reason: '${e.widget} overlaps the badge');
    }
  }
}

void main() {
  setUpAll(loadBundledFonts);

  for (final mode in SbMode.values) {
    for (final scale in [1.0, 1.3, 2.0]) {
      final tag = '${mode.name} x$scale';

      testWidgets('segmented badge never covers a label ($tag)', (tester) async {
        for (final labels in [_sexes, _themes]) {
          for (var i = 0; i < labels.length; i++) {
            await pumpHarness(
              tester,
              SbSegmented<int>(
                qaKey: 'g',
                choices: [for (var j = 0; j < labels.length; j++) SbChoice(value: j, label: labels[j])],
                value: i,
                onChanged: (_) {},
              ),
              mode: mode,
              scale: scale,
            );
            _expectBadgeClear(tester, qa('g.option.$i'));
            expect(tester.takeException(), isNull);
          }
        }
      });

      testWidgets('tiles badge never covers a label ($tag)', (tester) async {
        for (var i = 0; i < _species.length; i++) {
          await pumpHarness(
            tester,
            SbChoiceTiles<int>(
              qaKey: 'g',
              choices: [
                for (var j = 0; j < _species.length; j++)
                  SbChoice(value: j, label: _species[j], short: 'XX'),
              ],
              value: i,
              onChanged: (_) {},
            ),
            mode: mode,
            scale: scale,
          );
          _expectBadgeClear(tester, qa('g.option.$i'));
          expect(tester.takeException(), isNull);
        }
      });

      testWidgets('index chips badge never covers a digit or the shield ($tag)', (tester) async {
        for (final i in [0, 1, 3, 9]) {
          await pumpHarness(
            tester,
            SbIndexPicker(qaKey: 'g', value: i, onChanged: (_) {}),
            mode: mode,
            scale: scale,
          );
          _expectBadgeClear(tester, qa('g.option.${i == 0 ? 'none' : i}'));
          expect(tester.takeException(), isNull);
        }
      });
    }
  }
}
