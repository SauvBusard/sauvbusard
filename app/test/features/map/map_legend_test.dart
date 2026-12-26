import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/reference/codes.dart' as codes;
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/map_keys.dart';
import 'package:sauvbusard/features/map/map_legend.dart';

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
      'Observation : le rapace vu',
      'Nid : un poussin dans son nid',
      'Point jaune',
      'Cercle pointillé',
    ]) {
      expect(
        find.descendant(of: symbols, matching: find.textContaining(text)),
        findsOneWidget,
        reason: text,
      );
    }
    await _dispose(tester);
  });

  testWidgets('filter tiles draw the pictogram of the map', (tester) async {
    await _open(tester);
    final scrollable = find
        .descendant(of: qa(MapKeys.legendPanel), matching: find.byType(Scrollable))
        .first;
    for (final code in codes.species) {
      final tile = qa(MapKeys.layerSpecies(code));
      await tester.scrollUntilVisible(tile, 200, scrollable: scrollable);
      final badge = find.descendant(of: tile, matching: find.byType(SbSpeciesBadge));
      expect(badge, findsOneWidget, reason: code);
      expect(tester.widget<SbSpeciesBadge>(badge).species, code);
    }
    for (final status in codes.nestStatuses) {
      final tile = qa(MapKeys.layerNestStatus(status));
      await tester.scrollUntilVisible(tile, 200, scrollable: scrollable);
      final badge = find.descendant(of: tile, matching: find.byType(SbNestBadge));
      expect(badge, findsOneWidget, reason: status);
      expect(tester.widget<SbNestBadge>(badge).status, status);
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
    await tester.fling(
      qa(MapKeys.layerSpecies('pygargus')),
      const Offset(0, 400),
      2000,
    );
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
    await tester.tap(qa(MapKeys.layerSpecies('pygargus')));
    await settle(tester);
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
              MapKeys.refresh,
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
