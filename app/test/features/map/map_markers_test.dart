import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/map_cluster.dart';
import 'package:sauvbusard/features/map/map_providers.dart';
import 'package:sauvbusard/features/map/map_markers.dart';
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
      const MapClusterBubble(
        count: 2,
        distribution: {'pygargus': 2},
        nests: 1,
      ),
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
    final scale = tester.widget<Transform>(find.byType(Transform).first).transform.getMaxScaleOnAxis();
    expect(scale, greaterThan(1.2));
    await tester.pump(const Duration(milliseconds: 500));
    expect(container.read(newMarkerProvider), isNull);
    final settled = tester.widget<Transform>(find.byType(Transform).first).transform.getMaxScaleOnAxis();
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
}
