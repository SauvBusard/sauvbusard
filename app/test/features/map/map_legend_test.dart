import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart' show Icons;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/reference/codes.dart' as codes;
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/map_keys.dart';
import 'package:sauvbusard/features/map/map_legend.dart';
import 'package:sauvbusard/features/map/map_markers.dart';
import 'package:sauvbusard/features/map/map_providers.dart';

import '../../core/ui/ui_test_support.dart';
import 'map_golden_support.dart';
import 'map_test_support.dart';

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(412, 892),
  double scale = 1,
  SbMode mode = SbMode.light,
}) async {
  final db = memoryDatabase();
  addTearDown(db.close);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(mapApp(mode, scale, const MapScenario(), db: db));
  await settle(tester);
  await tester.tap(qa(MapKeys.legendToggle));
  await settle(tester);
  expect(qa(MapKeys.legendPanel), findsOneWidget);
  expect(qa(MapKeys.legendToggle), findsNothing);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(qa(key));
  await tester.pump();
  await tester.tap(qa(key));
  await settle(tester);
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

Finder get _title => find.descendant(
  of: qa(MapKeys.legendPanel),
  matching: find.text('Filtres et légende'),
);

Rect _sheetRect(WidgetTester tester) => tester.getRect(
  find
      .descendant(
        of: qa(MapKeys.legendPanel),
        matching: find.byType(DecoratedBox),
      )
      .first,
);

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('the legend explains the map symbols', (tester) async {
    await _open(tester);
    final symbols = qa(MapKeys.legendSymbols);
    await tester.scrollUntilVisible(
      symbols,
      200,
      scrollable: find
          .descendant(
            of: qa(MapKeys.legendPanel),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    for (final text in [
      'Observation : rapace de l',
      'Nid : coupe',
      'Étoile : votre saisie',
      'Contour pointillé',
    ]) {
      expect(
        find.descendant(of: symbols, matching: find.textContaining(text)),
        findsOneWidget,
        reason: text,
      );
    }
    await _dispose(tester);
  });

  testWidgets('the symbols come before the period and filters', (tester) async {
    await _open(tester);
    final symbols = tester.getTopLeft(qa(MapKeys.legendSymbols)).dy;
    expect(symbols, lessThan(tester.getTopLeft(qa(MapKeys.periodAll)).dy));
    expect(
      symbols,
      lessThan(tester.getTopLeft(qa(MapKeys.layerSpecies('pygargus'))).dy),
    );
    final own = find.descendant(
      of: qa(MapKeys.legendSymbols),
      matching: find.byWidgetPredicate((w) => w is SbMapGlyph && w.own),
    );
    expect(own, findsOneWidget);
    expect(tester.widget<SbMapGlyph>(own).size, markerGlyph);
    await _dispose(tester);
  });

  testWidgets('reset is disabled without filters, then resets and undoes', (
    tester,
  ) async {
    await _open(tester);
    SbButton reset() => tester.widget<SbButton>(
      find.byWidgetPredicate(
        (w) => w is SbButton && w.qaKey == MapKeys.filterReset,
      ),
    );
    expect(reset().onPressed, isNull);
    await _tap(tester, MapKeys.layerSpecies('pygargus'));
    expect(reset().onPressed, isNotNull);
    expect(find.textContaining('1 masqué'), findsOneWidget);
    await _tap(tester, MapKeys.filterReset);
    expect(reset().onPressed, isNull);
    expect(find.text('Filtres réinitialisés'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await settle(tester);
    expect(reset().onPressed, isNotNull);
    await _dispose(tester);
  });

  testWidgets('a hidden species keeps its text and shows an eye-off icon', (
    tester,
  ) async {
    await _open(tester);
    final chip = qa(MapKeys.layerSpecies('pygargus'));
    expect(
      find.descendant(
        of: chip,
        matching: find.byIcon(Icons.visibility_off_rounded),
      ),
      findsNothing,
    );
    await _tap(tester, MapKeys.layerSpecies('pygargus'));
    expect(
      find.descendant(
        of: chip,
        matching: find.byIcon(Icons.visibility_off_rounded),
      ),
      findsOneWidget,
    );
    await _dispose(tester);
  });

  testWidgets('dates are revealed on demand and each one clears alone', (
    tester,
  ) async {
    await _open(tester);
    expect(qa(MapKeys.dateFrom), findsNothing);
    await _tap(tester, MapKeys.datesToggle);
    expect(qa(MapKeys.dateFrom), findsOneWidget);
    expect(qa(MapKeys.dateFromClear), findsNothing);
    final container = ProviderScope.containerOf(
      tester.element(qa(MapKeys.legendPanel)),
    );
    final notifier = container.read(mapFiltersProvider.notifier);
    notifier.setFrom(DateTime(2026, 6, 1));
    notifier.setTo(DateTime(2026, 6, 30));
    await settle(tester);
    expect(find.text('Du 01/06/2026'), findsOneWidget);
    final size = tester.getSize(qa(MapKeys.dateFromClear));
    expect(size.width, greaterThanOrEqualTo(48));
    expect(size.height, greaterThanOrEqualTo(48));
    await _tap(tester, MapKeys.dateFromClear);
    expect(container.read(mapFiltersProvider).from, isNull);
    expect(container.read(mapFiltersProvider).to, isNotNull);
    await _tap(tester, MapKeys.dateToClear);
    expect(container.read(mapFiltersProvider).hasLayerFilters, isFalse);
    await _dispose(tester);
  });

  testWidgets('the pill shows the active count and what is hidden', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, MapKeys.layerSpecies('pygargus'));
    await tester.tap(qa(MapKeys.legendClose));
    await settle(tester);
    final pill = qa(MapKeys.legendToggle);
    expect(
      find.descendant(of: pill, matching: find.text('Filtres · 1 actif')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: pill,
        matching: find.textContaining('Busard cendré masqué'),
      ),
      findsOneWidget,
    );
    await _dispose(tester);
  });

  testWidgets('the pill says loading before the first data', (tester) async {
    final db = memoryDatabase();
    addTearDown(db.close);
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      mapApp(SbMode.light, 1, const MapScenario(loading: true), db: db),
    );
    await settle(tester);
    expect(
      find.descendant(
        of: qa(MapKeys.legendToggle),
        matching: find.textContaining('Chargement…'),
      ),
      findsOneWidget,
    );
    await _dispose(tester);
  });

  testWidgets('large text keeps the unit in the pill', (tester) async {
    final db = memoryDatabase();
    addTearDown(db.close);
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      mapApp(SbMode.light, 1.6, const MapScenario(), db: db),
    );
    await settle(tester);
    expect(
      find.descendant(
        of: qa(MapKeys.legendToggle),
        matching: find.textContaining(' obs. · '),
      ),
      findsOneWidget,
    );
    await _dispose(tester);
  });

  testWidgets('filter tiles draw the pictogram of the map', (tester) async {
    await _open(tester);
    final scrollable = find
        .descendant(
          of: qa(MapKeys.legendPanel),
          matching: find.byType(Scrollable),
        )
        .first;
    for (final code in codes.species) {
      final tile = qa(MapKeys.layerSpecies(code));
      await tester.scrollUntilVisible(tile, 200, scrollable: scrollable);
      final badge = find.descendant(
        of: tile,
        matching: find.byType(SbMapGlyph),
      );
      expect(badge, findsOneWidget, reason: code);
      expect(tester.widget<SbMapGlyph>(badge).species, code);
    }
    for (final status in codes.nestStatuses) {
      final tile = qa(MapKeys.layerNestStatus(status));
      await tester.scrollUntilVisible(tile, 200, scrollable: scrollable);
      final badge = find.descendant(
        of: tile,
        matching: find.byType(SbMapGlyph),
      );
      expect(badge, findsOneWidget, reason: status);
      expect(tester.widget<SbMapGlyph>(badge).nestStatus, status);
    }
    await _dispose(tester);
  });

  testWidgets('swiping the header down closes the legend', (tester) async {
    await _open(tester);
    await tester.fling(_title, const Offset(0, 300), 1500);
    await settle(tester);
    expect(qa(MapKeys.legendPanel), findsNothing);
    expect(qa(MapKeys.legendToggle), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('a slow drag of the header down past half closes it', (
    tester,
  ) async {
    await _open(tester);
    final height = _sheetRect(tester).height;
    await tester.drag(_title, Offset(0, height * 0.8));
    await settle(tester);
    expect(qa(MapKeys.legendPanel), findsNothing);
    await _dispose(tester);
  });

  testWidgets('swiping the content down from the top closes the legend', (
    tester,
  ) async {
    await _open(tester);
    await tester.fling(qa(MapKeys.legendSymbols), const Offset(0, 400), 2000);
    await settle(tester);
    expect(qa(MapKeys.legendPanel), findsNothing);
    await _dispose(tester);
  });

  testWidgets('dragging the header up expands, then a tap on the handle '
      'returns to half', (tester) async {
    await _open(tester);
    final half = _sheetRect(tester);
    await tester.drag(_title, const Offset(0, -300));
    await settle(tester);
    final full = _sheetRect(tester);
    expect(full.top, lessThan(half.top - 200));
    expect(
      full.height / (half.height / legendHalfSize),
      closeTo(legendFullSize, 0.02),
    );
    await tester.tap(qa(MapKeys.legendHandle));
    await settle(tester);
    expect(_sheetRect(tester).top, closeTo(half.top, 2));
    await _dispose(tester);
  });

  testWidgets('a tap on the map outside the sheet closes it', (tester) async {
    await _open(tester);
    final sheet = _sheetRect(tester);
    await tester.tapAt(Offset(sheet.left + 20, sheet.top - 30));
    await settle(tester);
    expect(qa(MapKeys.legendPanel), findsNothing);
    expect(qa(MapKeys.popup), findsNothing);
    await _dispose(tester);
  });

  testWidgets('the close button closes the legend and keeps filters', (
    tester,
  ) async {
    await _open(tester);
    await _tap(tester, MapKeys.layerSpecies('pygargus'));
    await tester.tap(qa(MapKeys.legendClose));
    await settle(tester);
    expect(qa(MapKeys.legendPanel), findsNothing);
    final pill = tester.widget<SbPressable>(
      find.descendant(
        of: qa(MapKeys.legendToggle),
        matching: find.byType(SbPressable),
      ),
    );
    expect(pill.semanticLabel, contains('Filtres actifs'));
    await _dispose(tester);
  });

  testWidgets('Android back closes the legend before leaving the map', (
    tester,
  ) async {
    await _open(tester);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(qa(MapKeys.legendPanel), findsNothing);
    expect(qa(MapKeys.view), findsOneWidget);
    await _dispose(tester);
  });

  testWidgets('screen readers get a close button and handle actions', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(
      tester.getSemantics(qa(MapKeys.legendClose)),
      isSemantics(
        label: 'Fermer la légende',
        isButton: true,
        hasTapAction: true,
      ),
    );
    final handle = tester.getSemantics(qa(MapKeys.legendHandle));
    expect(handle.label, 'Poignée de la légende');
    final actions = handle
        .getSemanticsData()
        .customSemanticsActionIds!
        .map((id) => CustomSemanticsAction.getAction(id)!.label)
        .toList();
    expect(actions, containsAll(['Fermer la légende', 'Agrandir']));
    final close = CustomSemanticsAction.getAction(
      handle.getSemanticsData().customSemanticsActionIds!.firstWhere(
        (id) =>
            CustomSemanticsAction.getAction(id)!.label == 'Fermer la légende',
      ),
    )!;
    handle.owner!.performAction(
      handle.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(close),
    );
    await settle(tester);
    expect(qa(MapKeys.legendPanel), findsNothing);
    semantics.dispose();
    await _dispose(tester);
  });

  for (final size in const [Size(320, 640), Size(360, 640)]) {
    for (final scale in const [1.0, 2.0]) {
      for (final mode in SbMode.values) {
        testWidgets(
          'close button never overlaps the legend content on '
          '${size.width.toInt()}x${size.height.toInt()} x$scale ${mode.name}',
          (tester) async {
            await _open(tester, size: size, scale: scale, mode: mode);
            expect(tester.takeException(), isNull);
            final close = tester.getRect(qa(MapKeys.legendClose));
            final sheet = _sheetRect(tester);
            expect(close.width, greaterThanOrEqualTo(48));
            expect(close.height, greaterThanOrEqualTo(48));
            expect(close.right, lessThanOrEqualTo(sheet.right));
            expect(close.top, greaterThanOrEqualTo(sheet.top));
            final icon = tester.getSize(
              find.descendant(
                of: qa(MapKeys.legendClose),
                matching: find.byType(Icon),
              ),
            );
            expect(icon, const Size(24, 24));
            final rows = [
              MapKeys.filterReset,
              MapKeys.count,
              MapKeys.layerNests,
              for (final s in codes.species) MapKeys.layerSpecies(s),
              for (final s in codes.nestStatuses) MapKeys.layerNestStatus(s),
            ];
            for (final key in rows) {
              for (final element in qa(key).evaluate()) {
                final box = element.renderObject! as RenderBox;
                if (!box.attached || !box.hasSize) continue;
                final rect = box.localToGlobal(Offset.zero) & box.size;
                expect(
                  rect.overlaps(close),
                  isFalse,
                  reason: '$key $rect vs $close',
                );
              }
            }
            expect(
              find.descendant(of: qa(MapKeys.legendPanel), matching: _title),
              findsOneWidget,
            );
            await tester.drag(_title, const Offset(0, -400));
            await settle(tester);
            expect(tester.takeException(), isNull);
            final closeFull = tester.getRect(qa(MapKeys.legendClose));
            expect(closeFull.top, greaterThanOrEqualTo(0));
            await tester.tap(qa(MapKeys.legendClose));
            await settle(tester);
            expect(qa(MapKeys.legendPanel), findsNothing);
            await _dispose(tester);
          },
        );
      }
    }
  }
}
