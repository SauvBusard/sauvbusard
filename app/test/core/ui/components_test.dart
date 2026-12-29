import 'dart:ui' show Tristate;


import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'ui_test_support.dart';

Finder qa(String id) => find.byKey(ValueKey<String>(id));

Size sizeOfQa(WidgetTester tester, String id) => tester.getSize(qa(id));

void main() {
  chartCardHeightTests();
  setUpAll(loadBundledFonts);

  group('SbButton', () {
    testWidgets('taps, ignores taps when disabled or loading', (tester) async {
      var taps = 0;
      await pumpHarness(
        tester,
        Column(
          children: [
            SbButton(label: 'Actif', onPressed: () => taps++, qaKey: 'a'),
            const SbButton(label: 'Inactif', onPressed: null, qaKey: 'b'),
            SbButton(label: 'Charge', onPressed: () => taps += 10, loading: true, qaKey: 'c'),
          ],
        ),
      );
      await tester.tap(qa('a'));
      await tester.tap(qa('b'));
      await tester.tap(qa('c'));
      expect(taps, 1);
    });

    testWidgets('is at least 48 high, 56 in plein soleil', (tester) async {
      for (final mode in SbMode.values) {
        await pumpHarness(
          tester,
          const SbButton(label: 'Ok', onPressed: _noop, qaKey: 'x'),
          mode: mode,
        );
        final expected = mode == SbMode.sun ? 56.0 : 48.0;
        expect(sizeOfQa(tester, 'x').height, greaterThanOrEqualTo(expected));
      }
    });

    testWidgets('exposes its label and the disabled state to accessibility', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHarness(tester, const SbButton(label: 'Enregistrer', onPressed: null));
      final node = tester.getSemantics(find.bySemanticsLabel('Enregistrer'));
      expect(node.flagsCollection.isEnabled, Tristate.isFalse);
      expect(node.flagsCollection.isButton, isTrue);
      handle.dispose();
    });
  });

  group('SbChoiceTiles', () {
    testWidgets('selects, announces selection and reveals the folded choices', (tester) async {
      String value = 'a';
      await pumpHarness(
        tester,
        StatefulBuilder(
          builder: (context, set) => SbChoiceTiles<String>(
            choices: const [
              SbChoice(value: 'a', label: 'Cendré', short: 'BC'),
              SbChoice(value: 'b', label: 'Roseaux', short: 'BDR'),
            ],
            moreChoices: const [SbChoice(value: 'c', label: 'Pâle', short: 'BP')],
            moreLabel: 'Pâle, Maillard',
            moreQaKey: 'more',
            qaKey: 'sp',
            value: value,
            onChanged: (v) => set(() => value = v),
          ),
        ),
      );
      expect(find.text('Pâle'), findsNothing);
      await tester.tap(qa('sp.option.b'));
      await tester.pump();
      expect(value, 'b');
      await tester.tap(qa('more'));
      await tester.pump();
      expect(find.text('Pâle'), findsOneWidget);
      expect(qa('more'), findsNothing);
    });

    testWidgets('opens expanded when the selection is in the folded part', (tester) async {
      await pumpHarness(
        tester,
        SbChoiceTiles<String>(
          choices: const [SbChoice(value: 'a', label: 'Cendré')],
          moreChoices: const [SbChoice(value: 'c', label: 'Pâle')],
          moreLabel: 'Plus',
          value: 'c',
          onChanged: (_) {},
        ),
      );
      expect(find.text('Pâle'), findsOneWidget);
    });

    testWidgets('keeps targets of 64 (72 in plein soleil)', (tester) async {
      for (final mode in [SbMode.light, SbMode.sun]) {
        await pumpHarness(
          tester,
          SbChoiceTiles<String>(
            choices: const [SbChoice(value: 'a', label: 'Cendré')],
            value: 'a',
            qaKey: 'sp',
            onChanged: (_) {},
          ),
          mode: mode,
        );
        expect(
          sizeOfQa(tester, 'sp.option.a').height,
          greaterThanOrEqualTo(mode == SbMode.sun ? 72 : 64),
        );
      }
    });

    testWidgets('passes to one column above 2.5 text scale', (tester) async {
      await pumpHarness(
        tester,
        SbChoiceTiles<String>(
          choices: const [
            SbChoice(value: 'a', label: 'Cendré'),
            SbChoice(value: 'b', label: 'Roseaux'),
          ],
          value: 'a',
          qaKey: 'sp',
          onChanged: (_) {},
        ),
        scale: 3,
      );
      final a = tester.getTopLeft(qa('sp.option.a'));
      final b = tester.getTopLeft(qa('sp.option.b'));
      expect(b.dy, greaterThan(a.dy));
      expect(b.dx, a.dx);
    });
  });

  group('SbSegmented', () {
    testWidgets('selects and collapses its columns with the text scale', (tester) async {
      String value = 'male';
      Widget build() => SbSegmented<String>(
            choices: const [
              SbChoice(value: 'male', label: 'Mâle'),
              SbChoice(value: 'female', label: 'Femelle'),
              SbChoice(value: 'pair', label: 'Couple'),
            ],
            value: value,
            qaKey: 'sex',
            onChanged: (v) => value = v,
          );
      await pumpHarness(tester, build());
      expect(tester.getTopLeft(qa('sex.option.female')).dy, tester.getTopLeft(qa('sex.option.male')).dy);
      await tester.tap(qa('sex.option.female'));
      expect(value, 'female');
      await pumpHarness(tester, build(), scale: 2);
      expect(
        tester.getTopLeft(qa('sex.option.female')).dy,
        greaterThan(tester.getTopLeft(qa('sex.option.male')).dy),
      );
    });
  });

  group('SbIndexPicker', () {
    testWidgets('selects an index, marks sensitive ones and describes the choice', (tester) async {
      var value = 1;
      await pumpHarness(
        tester,
        StatefulBuilder(
          builder: (context, set) => SbIndexPicker(
            value: value,
            qaKey: 'b',
            description: 'Milieu favorable',
            semanticLabelFor: (i) => 'Indice $i',
            onChanged: (v) => set(() => value = v),
          ),
        ),
      );
      expect(find.byIcon(Icons.shield_outlined), findsNWidgets(7));
      expect(find.text('Milieu favorable'), findsOneWidget);
      await tester.tap(qa('b.option.5'));
      await tester.pump();
      expect(value, 5);
    });

    testWidgets('chips are at least 48 high and 56 in plein soleil', (tester) async {
      await pumpHarness(tester, SbIndexPicker(value: 0, qaKey: 'b', onChanged: (_) {}), mode: SbMode.sun);
      expect(sizeOfQa(tester, 'b.option.3').height, greaterThanOrEqualTo(56));
    });

    testWidgets('uses 4 chips per row from 1.5 text scale', (tester) async {
      await pumpHarness(tester, SbIndexPicker(value: 0, qaKey: 'b', onChanged: (_) {}), scale: 1.5);
      expect(tester.getTopLeft(qa('b.option.4')).dy, greaterThan(tester.getTopLeft(qa('b.option.3')).dy));
      expect(tester.getTopLeft(qa('b.option.3')).dy, tester.getTopLeft(qa('b.option.none')).dy);
    });
  });

  group('SbStepper', () {
    testWidgets('steps within bounds', (tester) async {
      var value = 1;
      await pumpHarness(
        tester,
        StatefulBuilder(
          builder: (context, set) => SbStepper(
            value: value,
            min: 1,
            max: 3,
            qaKey: 's',
            onChanged: (v) => set(() => value = v),
          ),
        ),
      );
      await tester.tap(qa('s.dec'));
      expect(value, 1);
      for (var i = 0; i < 3; i++) {
        await tester.tap(qa('s.inc'));
        await tester.pump();
      }
      expect(value, 3);
    });

    testWidgets('long press repeats after 400 ms at 8 steps per second', (tester) async {
      var value = 0;
      await pumpHarness(
        tester,
        StatefulBuilder(
          builder: (context, set) => SbStepper(
            value: value,
            max: 99,
            qaKey: 's',
            onChanged: (v) => set(() => value = v),
          ),
        ),
      );
      final gesture = await tester.startGesture(tester.getCenter(qa('s.inc')));
      await tester.pump(const Duration(milliseconds: 399));
      expect(value, 0);
      await tester.pump(const Duration(milliseconds: 2));
      expect(value, 1);
      await tester.pump(const Duration(milliseconds: 1000));
      expect(value, greaterThanOrEqualTo(8));
      await gesture.up();
      final frozen = value;
      await tester.pump(const Duration(milliseconds: 500));
      expect(value, frozen);
    });

    testWidgets('typing a value clamps to the bounds', (tester) async {
      var value = 3;
      await pumpHarness(
        tester,
        SbStepper(value: value, max: 10, qaKey: 's', onChanged: (v) => value = v),
      );
      await tester.enterText(find.byType(EditableText), '42');
      expect(value, 10);
    });

    testWidgets('a blank value stays blank and clears without becoming zero', (tester) async {
      int? value;
      var cleared = 0;
      await pumpHarness(
        tester,
        StatefulBuilder(
          builder: (context, set) => SbStepper(
            value: value,
            qaKey: 's',
            onChanged: (v) => set(() => value = v),
            onCleared: () => set(() {
              cleared++;
              value = null;
            }),
          ),
        ),
      );
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, isEmpty);
      await tester.tap(qa('s.inc'));
      await tester.pump();
      expect(value, 1);
      await tester.enterText(find.byType(EditableText), '');
      expect(cleared, 1);
      expect(value, isNull);
      await tester.tap(qa('s.dec'));
      await tester.pump();
      expect(value, 0);
    });

    testWidgets('three digits stay readable at text scale 2', (tester) async {
      await pumpHarness(
        tester,
        SbStepper(value: 128, qaKey: 's', onChanged: (_) {}),
        scale: 2,
      );
      final field = tester.getSize(find.byType(TextField));
      final text = tester.renderObject<RenderBox>(find.byType(EditableText)).size;
      expect(text.width, lessThanOrEqualTo(field.width));
      final painter = TextPainter(
        text: TextSpan(
          text: '128',
          style: tester.widget<EditableText>(find.byType(EditableText)).style,
        ),
        textDirection: TextDirection.ltr,
        textScaler: const TextScaler.linear(2),
      )..layout();
      expect(painter.width, lessThanOrEqualTo(field.width));
    });
  });

  group('SbTextField', () {
    testWidgets('toggles password visibility and shows the counter', (tester) async {
      await pumpHarness(
        tester,
        const SbTextField(
          label: 'Mot de passe',
          obscure: true,
          showLabel: 'Afficher',
          hideLabel: 'Masquer',
          initialValue: 'abc',
          maxLength: 10,
          counter: true,
        ),
      );
      expect(tester.widget<EditableText>(find.byType(EditableText)).obscureText, isTrue);
      expect(find.text('3/10'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Afficher'));
      await tester.pump();
      expect(tester.widget<EditableText>(find.byType(EditableText)).obscureText, isFalse);
    });

    testWidgets('shows the error below the field', (tester) async {
      await pumpHarness(tester, const SbTextField(label: 'Nom', errorText: 'Obligatoire'));
      expect(find.text('Obligatoire'), findsOneWidget);
    });
  });

  group('SbPickerField', () {
    testWidgets('shows the placeholder when empty and clears when filled', (tester) async {
      var cleared = false;
      final handle = tester.ensureSemantics();
      await pumpHarness(
        tester,
        Column(
          children: [
            const SbPickerField(placeholder: 'Non renseignée', onTap: _noop, qaKey: 'e'),
            SbPickerField(value: 'Blé', onTap: _noop, onClear: () => cleared = true, clearLabel: 'Effacer'),
          ],
        ),
      );
      expect(find.text('Non renseignée'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Effacer').first);
      expect(cleared, isTrue);
      handle.dispose();
    });
  });

  group('SbSyncChip', () {
    testWidgets('hides the badge at zero and shows labels per state', (tester) async {
      await pumpHarness(
        tester,
        const Column(
          children: [
            SbSyncChip(state: SbSyncState.upToDate, label: 'À jour', badgeQaKey: 'b0', labelQaKey: 'l0'),
            SbSyncChip(state: SbSyncState.pending, label: 'À envoyer', count: 2, badgeQaKey: 'b2'),
            SbSyncChip(state: SbSyncState.failed, label: 'Échec', count: 1),
          ],
        ),
      );
      expect(qa('b0'), findsNothing);
      expect(find.descendant(of: qa('b2'), matching: find.text('2')), findsOneWidget);
      expect(find.text('À jour'), findsOneWidget);
      expect(find.text('Échec'), findsOneWidget);
    });

    testWidgets('keeps a short label for offline and failed above 1.5 text scale', (tester) async {
      await pumpHarness(
        tester,
        const Column(
          children: [
            SbSyncChip(state: SbSyncState.offline, label: 'Hors ligne'),
            SbSyncChip(state: SbSyncState.failed, label: '1 à corriger'),
          ],
        ),
        scale: 2,
      );
      expect(find.text('Hors ligne'), findsOneWidget);
      expect(find.text('1 à corriger'), findsOneWidget);
    });

    testWidgets('gives offline its own tone and a full target height', (tester) async {
      await pumpHarness(
        tester,
        const Column(
          children: [
            SbSyncChip(state: SbSyncState.upToDate, label: 'À jour'),
            SbSyncChip(state: SbSyncState.offline, label: 'Hors ligne'),
          ],
        ),
      );
      final upToDate = tester.widget<Text>(find.text('À jour')).style!.color;
      final offline = tester.widget<Text>(find.text('Hors ligne')).style!.color;
      expect(offline, isNot(upToDate));
      final context = tester.element(find.text('Hors ligne'));
      final box = find.ancestor(of: find.text('Hors ligne'), matching: find.byType(Container)).first;
      expect(tester.getSize(box).height, greaterThanOrEqualTo(context.sb.target));
    });

    testWidgets('keeps only the icon above 1.5 text scale', (tester) async {
      await pumpHarness(
        tester,
        const SbSyncChip(state: SbSyncState.upToDate, label: 'À jour'),
        scale: 2,
      );
      expect(find.text('À jour'), findsNothing);
    });

    testWidgets('does not spin with reduced motion', (tester) async {
      await pumpHarness(
        tester,
        const SbSyncChip(state: SbSyncState.sending, label: 'Envoi…', count: 1),
        disableAnimations: true,
      );
      final transition = tester.widget<RotationTransition>(find.descendant(of: find.byType(SbSyncChip), matching: find.byType(RotationTransition)));
      expect(transition.turns.value, 0);
    });
  });

  group('SbNavBar', () {
    Widget bar({int? selected = 0, void Function(int)? onSelected, bool pending = false}) {
      final items = [
        const SbNavItem(label: 'Carte', icon: Icons.map_outlined, qaKey: 'n.map'),
        const SbNavItem(label: 'Saisies', icon: Icons.list_alt_rounded, qaKey: 'n.mine'),
        const SbNavItem(label: 'Nids', icon: Icons.egg_outlined, qaKey: 'n.nests'),
        const SbNavItem(label: 'Stats', icon: Icons.bar_chart_rounded, qaKey: 'n.stats'),
      ];
      return SbNavBar(
        leading: pending ? items.take(2).toList() : items.take(2).toList(),
        trailing: pending ? const [] : items.skip(2).toList(),
        selectedIndex: selected,
        onSelected: onSelected ?? (_) {},
        capture: const SbCaptureButton(onPressed: _noop, label: 'Observer', qaKey: 'fab'),
      );
    }

    testWidgets('navigates and exposes the selected destination', (tester) async {
      final handle = tester.ensureSemantics();
      int? tapped;
      await pumpHarness(tester, bar(onSelected: (i) => tapped = i));
      await tester.tap(qa('n.nests'));
      expect(tapped, 2);
      final node = tester.getSemantics(find.bySemanticsLabel('Carte'));
      expect(node.flagsCollection.isSelected, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('central button is 64 (72 in plein soleil) and tappable on its protruding part', (tester) async {
      for (final mode in [SbMode.light, SbMode.sun]) {
        await pumpHarness(tester, bar(), mode: mode);
        expect(sizeOfQa(tester, 'fab'), Size.square(mode == SbMode.sun ? 72 : 64));
      }
      var taps = 0;
      await pumpHarness(
        tester,
        SbNavBar(
          leading: const [SbNavItem(label: 'A', icon: Icons.map_outlined)],
          selectedIndex: 0,
          onSelected: (_) {},
          capture: SbCaptureButton(onPressed: () => taps++, label: 'Observer', qaKey: 'fab'),
        ),
      );
      final top = tester.getTopLeft(qa('fab')) + Offset(tester.getSize(qa('fab')).width / 2, 0);
      await tester.tapAt(top + const Offset(0, 4));
      expect(taps, 1);
    });

    testWidgets('all destinations are at least 48 wide and tall (56 in plein soleil)', (tester) async {
      for (final mode in [SbMode.light, SbMode.sun]) {
        await pumpHarness(tester, bar(), mode: mode);
        for (final key in ['n.map', 'n.mine', 'n.nests', 'n.stats']) {
          final size = sizeOfQa(tester, key);
          final min = mode == SbMode.sun ? 56 : 48;
          expect(size.width, greaterThanOrEqualTo(min));
          expect(size.height, greaterThanOrEqualTo(min));
        }
      }
    });

    testWidgets('survives 2.0 text scale with the labels capped at 1.3', (tester) async {
      await pumpHarness(tester, bar(), scale: 2);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the Observer label is never shrunk below the tab labels', (tester) async {
      for (final scale in [1.0, 2.0]) {
        await pumpHarness(tester, bar(), scale: scale);
        final observe = find.text('Observer');
        final tab = find.text('Saisies');
        expect(find.ancestor(of: observe, matching: find.byType(FittedBox)), findsNothing);
        double rendered(Finder f) {
          final p = tester.renderObject<RenderParagraph>(f);
          return p.textScaler.scale(p.text.style!.fontSize!);
        }
        expect(rendered(observe), greaterThanOrEqualTo(rendered(tab)));
        expect(rendered(observe), greaterThanOrEqualTo(13));
      }
    });
  });

  group('SbLifecycle', () {
    Widget lifecycle(String status) => SbLifecycle(
          status: status,
          labels: const {
            'suspected': 'Supposé',
            'located': 'Localisé',
            'marked': 'Jalonné',
            'protected': 'Protégé',
            'fledged': 'Envol',
            'fledged_cleared': 'Retiré',
          },
          dates: const {'suspected': '02/06'},
          semanticLabel: 'Cycle du nid : étape 4 sur 6',
        );

    testWidgets('exposes one sentence to screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHarness(tester, lifecycle('protected'));
      expect(find.bySemanticsLabel('Cycle du nid : étape 4 sur 6'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('switches to a vertical list when the text is enlarged', (tester) async {
      await pumpHarness(tester, lifecycle('protected'), scale: 2);
      final first = tester.getTopLeft(find.text('Supposé'));
      final last = tester.getTopLeft(find.text('Retiré'));
      expect(last.dy, greaterThan(first.dy));
      expect(last.dx, first.dx);
    });
  });

  group('markers', () {
    testWidgets('species badge draws the silhouette with its letter from 32 up', (tester) async {
      await pumpHarness(
        tester,
        const Row(children: [SbSpeciesBadge(species: 'cyaneus'), SbSpeciesBadge(species: 'cyaneus', size: 24)]),
      );
      expect(find.byType(SbIcon), findsNWidgets(2));
      expect(find.text('BSM'), findsNothing);
      expect(find.text('S'), findsOneWidget);
    });

    testWidgets('the species badge text ignores the user text scale', (tester) async {
      await pumpHarness(tester, const Align(alignment: Alignment.topLeft, child: SbSpeciesBadge(species: 'cyaneus')), scale: 2);
      expect(tester.getSize(find.byType(SbSpeciesBadge)), const Size(36, 36));
    });

    testWidgets('cluster bubbles grow with the count', (tester) async {
      expect(SbClusterBubble.sizeFor(9), 36);
      expect(SbClusterBubble.sizeFor(10), 44);
      expect(SbClusterBubble.sizeFor(100), 52);
    });

    testWidgets('final nest statuses are drawn at 80 percent on the map', (tester) async {
      double bodyWidth(WidgetTester t) {
        final widths = t
            .widgetList<Container>(find.descendant(of: find.byType(SbNestBadge), matching: find.byType(Container)))
            .map((c) => c.constraints?.maxWidth)
            .whereType<double>()
            .where((w) => w < 100);
        return widths.reduce((a, b) => a > b ? a : b);
      }

      await pumpHarness(tester, const SbNestBadge(status: 'protected'));
      expect(bodyWidth(tester), 36);
      await pumpHarness(tester, const SbNestBadge(status: 'failed'));
      expect(bodyWidth(tester), closeTo(28.8, 0.001));
    });
  });

  group('SbStatTile', () {
    testWidgets('reads label, value and context as one sentence', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpHarness(
        tester,
        const SbStatTile(label: 'Taux de réussite', value: '50 %', detail: '1 nid sur 2'),
      );
      expect(find.bySemanticsLabel('Taux de réussite, 50 %, 1 nid sur 2'), findsOneWidget);
      handle.dispose();
    });
  });

  group('SbFormat', () {
    test('french numbers, units and dates', () {
      expect(SbFormat.decimal(0.21), '0,21');
      expect(SbFormat.decimal(-0.5, digits: 1), '\u22120,5');
      expect(SbFormat.integer(12345), '12\u00A0345');
      expect(SbFormat.distance(850), '850\u00A0m');
      expect(SbFormat.distance(2400), '2,4\u00A0km');
      expect(SbFormat.measure(98, 'mm'), '98\u00A0mm');
      expect(SbFormat.percent(0.5), '50\u00A0%');
      expect(SbFormat.date(DateTime(2026, 6, 5)), '05/06/2026');
      expect(SbFormat.time(DateTime(2026, 6, 5, 9, 4)), '09:04');
      expect(SbFormat.longDate(DateTime(2026, 6, 1)), '1er juin 2026');
      expect(SbFormat.duration(12), '0:12');
      expect(SbFormat.bearing(28), '28\u00B0\u00A0nord-est');
      expect(SbFormat.accuracy(8), '\u00B1\u00A08\u00A0m');
      expect(SbFormat.coordinates(48.68, 5.89), '48,68000 \u00B7 5,89000');
      expect(
        SbFormat.relativeDay(DateTime(2026, 6, 14), DateTime(2026, 6, 15), today: 'a', yesterday: 'h'),
        'h',
      );
      expect(
        SbFormat.relativeDay(DateTime(2025, 6, 10), DateTime(2026, 6, 15), today: 'a', yesterday: 'h'),
        '10 juin 2025',
      );
      expect(
        SbFormat.relativeDay(DateTime(2026, 6, 10), DateTime(2026, 6, 15), today: 'a', yesterday: 'h'),
        '10 juin',
      );
    });
  });

  group('icons', () {
    test('every icon of the contract builds non empty paths', () {
      expect(SbIcons.all.length, 49);
      for (final icon in SbIcons.all.values) {
        expect(icon.paths, isNotEmpty, reason: icon.name);
        expect(icon.builtPaths.every((p) => p.computeMetrics().isNotEmpty), isTrue, reason: icon.name);
      }
    });

    test('lookups used by the screens resolve', () {
      for (final code in SbSpecies.all.keys) {
        expect(SbIcons.byName('species_$code'), isNotNull);
      }
      for (final code in ['male', 'female', 'pair', 'immature', 'female_type', 'unknown']) {
        expect(SbIcons.byName('sex_$code'), isNotNull);
      }
      for (var i = 0; i < 10; i++) {
        expect(SbIcons.byName('breeding_$i'), isNotNull);
      }
      for (final code in SbNestStatus.all.keys) {
        expect(sbStatusIcon(code), isNotNull);
      }
    });
  });

  group('motion', () {
    testWidgets('durations are zero with reduced motion', (tester) async {
      late Duration reduced;
      late Duration normal;
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(builder: (context) {
            reduced = sbDuration(context, 150);
            return MediaQuery(
              data: const MediaQueryData(),
              child: Builder(builder: (context) {
                normal = sbDuration(context, 150);
                return const SizedBox();
              }),
            );
          }),
        ),
      );
      expect(reduced, Duration.zero);
      expect(normal, const Duration(milliseconds: 150));
    });
  });
}

void _noop() {}

void chartCardHeightTests() {
  group('SbChartCard height', () {
    testWidgets('defaults to 200 and honours an explicit height', (tester) async {
      await pumpHarness(tester, const SbChartCard(title: 'A', chart: SizedBox.expand(key: ValueKey('c1'))));
      expect(sizeOfQa(tester, 'c1').height, 200);
      await pumpHarness(
        tester,
        const SbChartCard(title: 'A', height: 320, chart: SizedBox.expand(key: ValueKey('c2'))),
      );
      expect(sizeOfQa(tester, 'c2').height, 320);
    });
  });
}
