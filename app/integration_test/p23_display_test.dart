import 'package:material_ui/material_ui.dart' show ButtonStyleButton, InkWell, ListTile, Theme;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> tour(WidgetTester tester, String prefix) async {
  await tapQa(tester, 'shell.nav.map');
  await waitFor(tester, byQa('map.view'));
  await qaShot(tester, '$prefix.map');
  await tapQa(tester, 'capture.fab');
  await waitFor(tester, byQa('capture.screen'));
  await settle(tester);
  await qaShot(tester, '$prefix.capture');
  await tapQa(tester, 'capture.close');
  await tapQa(tester, 'shell.nav.nests');
  await tapQa(tester, 'nests.new');
  await waitFor(tester, byQa('nest_form.screen'));
  await settle(tester);
  await qaShot(tester, '$prefix.nest');
  await goBack(tester);
  await tapQa(tester, 'shell.nav.stats');
  await waitFor(tester, byQa('stats.screen'));
  await settle(tester);
  await qaShot(tester, '$prefix.stats');
}

Future<void> noLayoutError(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 200));
  final error = tester.takeException();
  expect(error, isNull, reason: 'erreur de rendu : $error');
}

double targetHeight(WidgetTester tester, String key) {
  final ancestor = find.ancestor(
    of: byQa(key),
    matching: find.byWidgetPredicate((w) => w is ListTile || w is ButtonStyleButton || w is InkWell),
  );
  final box = ancestor.evaluate().isEmpty ? byQa(key) : ancestor.first;
  return tester.getSize(box).height;
}

void main() {
  initBinding();

  testWidgets('P23 Affichage', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P23.01', 'Thème sombre', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.theme.dark');
      await settle(tester);
      final brightness = Theme.of(tester.element(byQa('settings.theme.dark'))).brightness;
      expect(brightness, Brightness.dark);
      await tour(tester, 'P23.01');
      await noLayoutError(tester);
    });

    await qaStep(tester, 'P23.02', 'Échelle de texte 1,5', () async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      await tour(tester, 'P23.02');
      await noLayoutError(tester);
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await qaStep(tester, 'P23.02b', 'Échelle de texte 2 : noms d\'espèces entiers, aucun mot coupé', () async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tapQa(tester, 'shell.nav.map');
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      for (final (code, name) in [('pygargus', 'Cendré'), ('aeruginosus', 'Roseaux'), ('unknown', 'Indéterminé')]) {
        final text = find.descendant(of: byQa('capture.species.option.$code'), matching: find.text(name));
        expect(text, findsOneWidget, reason: name);
        expect(tester.getSize(text).height, lessThan(60), reason: '$name tient sur une ligne');
      }
      await noLayoutError(tester);
      await tapQa(tester, 'capture.close');
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    await qaStep(tester, 'P23.03', 'Mode plein soleil', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.sun_mode');
      await settle(tester);
      await tapQa(tester, 'shell.nav.map');
      await waitFor(tester, byQa('capture.fab'));
      final size = tester.getSize(byQa('capture.fab'));
      expect(size.shortestSide, greaterThanOrEqualTo(56));
      await tapQa(tester, 'shell.nav.settings');
      for (final key in ['settings.theme.dark', 'settings.sun_mode', 'settings.logout']) {
        await revealQa(tester, key);
        expect(targetHeight(tester, key), greaterThanOrEqualTo(56), reason: key);
      }
    });
    qaFinish();
  });
}
