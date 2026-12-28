import 'dart:ui' show Tristate;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/map_cluster.dart';
import 'package:sauvbusard/features/map/map_providers.dart';
import 'package:sauvbusard/features/map/map_markers.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:sauvbusard/features/map/map_models.dart';

import '../../core/ui/ui_test_support.dart';
import 'map_golden_support.dart';

void main() {
  test('items at the same position stack', () {
    final groups = groupMapItems(
      VisibleMap(
        observations: [
          obs('A', 48.1, 6.1),
          obs('B', 48.1, 6.1, species: 'cyaneus'),
          obs('C', 48.2, 6.1),
          obs('X', 48.5, 5.8),
        ],
        nests: [nest('N', 48.5, 5.8), nest('M', 48.1, 6.1)],
      ),
    );
    expect(groups.map((g) => g.items.length).toList()..sort(), [1, 2, 3]);
    final stack = groups.firstWhere((g) => g.items.length == 3);
    expect(stack.distribution, {'pygargus': 2, 'cyaneus': 1});
  });

  test('a stack holding a nest reports it', () {
    final groups = groupMapItems(
      VisibleMap(
        observations: [obs('A', 48.1, 6.1)],
        nests: [nest('N', 48.1, 6.1)],
      ),
    );
    final stack = groups.single;
    expect(stack.nestCount, 1);
    final marker = exactMarker(
      stack,
      pending: const {},
      me: null,
      onItem: (_) {},
      onStack: (_) {},
    );
    expect((marker.key! as MapMarkerKey).nests, 1);
  });

  testWidgets('stack and cluster bubbles flag nests', (tester) async {
    await pumpHarness(
      tester,
      const MapClusterBubble(count: 2, distribution: {'pygargus': 2}, nests: 1),
      disableAnimations: true,
    );
    expect(find.byType(SbNestCup), findsOneWidget);
    await pumpHarness(
      tester,
      const MapClusterBubble(count: 2, distribution: {'pygargus': 2}),
      disableAnimations: true,
    );
    expect(find.byType(SbNestCup), findsNothing);
  });

  test('cluster weight sums stacked markers', () {
    final a = MapMarkerKey('a', const {'pygargus': 2});
    final b = MapMarkerKey('b', const {'cyaneus': 1});
    expect(a.weight + b.weight, 3);
  });

  testWidgets('the new marker pulses once and clears itself', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(newMarkerProvider.notifier).mark('A');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(),
            child: PulseOnce(id: 'A', child: SizedBox(width: 20, height: 20)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(newMarkerProvider), 'A');
    final scale = tester
        .widget<Transform>(find.byType(Transform).first)
        .transform
        .getMaxScaleOnAxis();
    expect(scale, greaterThan(1.2));
    await tester.pump(const Duration(milliseconds: 500));
    expect(container.read(newMarkerProvider), isNull);
    final settled = tester
        .widget<Transform>(find.byType(Transform).first)
        .transform
        .getMaxScaleOnAxis();
    expect(settled, 1);
  });

  testWidgets('another marker does not pulse', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(newMarkerProvider.notifier).mark('A');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(),
            child: PulseOnce(id: 'B', child: SizedBox(width: 20, height: 20)),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(container.read(newMarkerProvider), 'A');
  });

  Marker marker(String? selectedId, {bool sun = false}) => exactMarker(
    groupMapItems(
      VisibleMap(observations: [obs('A', 48.1, 6.1)], nests: const []),
    ).single,
    pending: const {},
    me: null,
    onItem: (_) {},
    onStack: (_) {},
    selectedId: selectedId,
    sun: sun,
  );

  test('marker hit box is 48 px, 56 px in the sun theme', () {
    expect(marker(null).width, 48);
    expect(marker(null).height, 48);
    expect(marker(null, sun: true).width, 56);
    expect(marker(null, sun: true).height, 56);
    expect(markerBoxFor(false), 48);
    expect(markerBoxFor(true), 56);
  });

  testWidgets('the selected marker shows a ring and says it is selected', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await pumpHarness(
      tester,
      ProviderScope(child: marker('A').child),
      disableAnimations: true,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel(RegExp('Busard')))
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    final ring = tester.getSize(find.byType(SbMapGlyph).first);
    expect(ring.width, markerGlyph);
    await pumpHarness(
      tester,
      ProviderScope(child: marker('other').child),
      disableAnimations: true,
    );
    expect(
      tester
          .getSemantics(find.bySemanticsLabel(RegExp('Busard')))
          .flagsCollection
          .isSelected,
      Tristate.isFalse,
    );
    handle.dispose();
  });

  testWidgets(
    'the cluster count is at least 13 px and bubbles at least 36 px',
    (tester) async {
      for (final count in [5, 50, 500, 5000]) {
        await pumpHarness(
          tester,
          MapClusterBubble(count: count, distribution: const {'pygargus': 1}),
          disableAnimations: true,
        );
        final text = tester.widget<Text>(find.byType(Text));
        expect(text.style!.fontSize, greaterThanOrEqualTo(13));
        expect(MapClusterBubble.sizeFor(count), inInclusiveRange(36, 48));
      }
    },
  );
}
