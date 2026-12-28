import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'ui_test_support.dart';

Finder qa(String id) => find.byKey(ValueKey<String>(id));

const _choices = [
  SbChoice<String>(value: 'a', code: 'a', label: 'Busard cendré', short: 'BC'),
  SbChoice<String>(
    value: 'b',
    code: 'b',
    label: 'Busard des roseaux',
    short: 'BR',
  ),
  SbChoice<String>(
    value: 'c',
    code: 'c',
    label: 'Busard Saint-Martin',
    short: 'BSM',
  ),
  SbChoice<String>(value: 'd', code: 'd', label: 'Indéterminé'),
];

BoxDecoration _decoration(WidgetTester tester, String option) {
  final container = find
      .descendant(of: qa(option), matching: find.byType(Container))
      .evaluate()
      .map((e) => e.widget as Container)
      .firstWhere(
        (c) =>
            c.decoration is BoxDecoration &&
            (c.decoration as BoxDecoration).border != null,
      );
  return container.decoration! as BoxDecoration;
}

void main() {
  setUpAll(loadBundledFonts);

  for (final mode in SbMode.values) {
    final colors = SbTheme.of(mode).colors;

    testWidgets('default tiles are outlined with a default badge ($mode)', (
      tester,
    ) async {
      await pumpHarness(
        tester,
        SbChoiceTiles<String>(
          qaKey: 'g',
          choices: _choices,
          value: 'd',
          isDefault: true,
          onChanged: (_) {},
        ),
        mode: mode,
      );
      final deco = _decoration(tester, 'g.option.d');
      expect(deco.color, colors.surface);
      expect(
        deco.border!.top.color,
        mode == SbMode.sun ? colors.ink : colors.primary,
      );
      expect(
        find.descendant(
          of: qa('g.option.d'),
          matching: find.byKey(sbDefaultBadgeKey),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: qa('g.option.d'),
          matching: find.byKey(sbSelectedBadgeKey),
        ),
        findsNothing,
      );
      final text = tester.widget<Text>(
        find.descendant(
          of: qa('g.option.d'),
          matching: find.text('Indéterminé'),
        ),
      );
      expect(text.style!.color, colors.ink);
    });

    testWidgets('chosen tiles are solid ($mode)', (tester) async {
      await pumpHarness(
        tester,
        SbChoiceTiles<String>(
          qaKey: 'g',
          choices: _choices,
          value: 'd',
          onChanged: (_) {},
        ),
        mode: mode,
      );
      expect(_decoration(tester, 'g.option.d').color, colors.selected);
      expect(
        find.descendant(
          of: qa('g.option.d'),
          matching: find.byKey(sbSelectedBadgeKey),
        ),
        findsOneWidget,
      );
      expect(find.byKey(sbDefaultBadgeKey), findsNothing);
    });

    testWidgets('default segment is outlined ($mode)', (tester) async {
      await pumpHarness(
        tester,
        SbSegmented<String>(
          qaKey: 'g',
          choices: _choices,
          value: 'd',
          isDefault: true,
          onChanged: (_) {},
        ),
        mode: mode,
      );
      expect(_decoration(tester, 'g.option.d').color, colors.surface);
      expect(find.byKey(sbDefaultBadgeKey), findsOneWidget);
      expect(find.byKey(sbSelectedBadgeKey), findsNothing);
    });
  }

  testWidgets(
    'default tile is announced as par défaut and tapping the same value reports it',
    (tester) async {
      final handle = tester.ensureSemantics();
      String? tapped;
      await pumpHarness(
        tester,
        SbChoiceTiles<String>(
          qaKey: 'g',
          choices: _choices,
          value: 'd',
          isDefault: true,
          defaultLabel: 'par défaut',
          onChanged: (v) => tapped = v,
        ),
      );
      expect(
        tester.getSemantics(qa('g.option.d')).label,
        'Indéterminé, par défaut',
      );
      expect(tester.getSemantics(qa('g.option.a')).label, 'Busard cendré');
      await tester.tap(qa('g.option.d'));
      expect(tapped, 'd');
      handle.dispose();
    },
  );

  testWidgets('tiles keep two columns at text scale 2.0 while every word fits', (
    tester,
  ) async {
    await pumpHarness(
      tester,
      SbChoiceTiles<String>(
        qaKey: 'g',
        choices: _choices.where((o) => o.value != 'd').toList(),
        value: 'a',
        onChanged: (_) {},
      ),
      scale: 2.0,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(qa('g.option.a')).dy,
      tester.getTopLeft(qa('g.option.b')).dy,
    );
  });

  testWidgets('tiles drop to one column rather than break a word', (
    tester,
  ) async {
    await pumpHarness(
      tester,
      SbChoiceTiles<String>(
        qaKey: 'g',
        choices: _choices,
        value: 'a',
        onChanged: (_) {},
      ),
      scale: 2.0,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(qa('g.option.b')).dy,
      greaterThan(tester.getTopLeft(qa('g.option.a')).dy),
    );
    expect(tester.getSize(find.text('Indéterminé')).height, lessThan(60));
  });

  testWidgets('tiles fall back to one column beyond text scale 2.5', (
    tester,
  ) async {
    await pumpHarness(
      tester,
      SbChoiceTiles<String>(
        qaKey: 'g',
        choices: _choices,
        value: 'a',
        onChanged: (_) {},
      ),
      scale: 3.0,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getTopLeft(qa('g.option.b')).dy,
      greaterThan(tester.getTopLeft(qa('g.option.a')).dy),
    );
  });
}
