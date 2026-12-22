import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'ui_test_support.dart';

Widget _sheet() {
  const gap = SizedBox(height: 12);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SbSegmented<int>(
        choices: const [
          SbChoice(value: 0, label: 'Mâle'),
          SbChoice(value: 1, label: 'Femelle'),
          SbChoice(value: 2, label: 'Couple'),
          SbChoice(value: 3, label: 'Indéterminé', short: 'Indét.'),
        ],
        value: 3,
        onChanged: (_) {},
      ),
      gap,
      SbSegmented<int>(
        choices: const [
          SbChoice(value: 0, label: 'Système'),
          SbChoice(value: 1, label: 'Clair'),
          SbChoice(value: 2, label: 'Sombre'),
        ],
        value: 0,
        onChanged: (_) {},
      ),
      gap,
      SbChoiceTiles<int>(
        choices: const [
          SbChoice(value: 0, label: 'Busard cendré', short: 'BC'),
          SbChoice(value: 1, label: 'Busard des roseaux', short: 'BDR'),
          SbChoice(value: 2, label: 'Busard Saint-Martin', short: 'BSM'),
          SbChoice(value: 3, label: 'Indéterminé'),
        ],
        value: 1,
        onChanged: (_) {},
      ),
      gap,
      SbIndexPicker(value: 3, onChanged: (_) {}),
      gap,
      SbIndexPicker(value: 0, onChanged: (_) {}),
    ],
  );
}

void main() {
  setUpAll(loadBundledFonts);

  for (final mode in SbMode.values) {
    for (final scale in [1.0, 1.3, 2.0]) {
      final name = 'selection_${mode.name}_x$scale';
      testWidgets('golden $name', (tester) async {
        final key = GlobalKey();
        await pumpHarness(tester, _sheet(), mode: mode, scale: scale, boundaryKey: key);
        expect(tester.takeException(), isNull);
        await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
      }, skip: !Platform.isLinux);
    }
  }
}
