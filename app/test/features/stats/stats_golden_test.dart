import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/stats/stats_keys.dart';

import '../../core/ui/ui_test_support.dart';
import '../map/map_test_support.dart';
import 'stats_golden_support.dart';

typedef _Prepare = Future<void> Function(WidgetTester tester);

class _State {
  const _State(
    this.name,
    this.scenario, {
    this.prepare,
    this.scales = const [1.0],
    this.tall = false,
  });

  final String name;
  final StatsScenario scenario;
  final _Prepare? prepare;
  final List<double> scales;
  final bool tall;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await reveal(tester, key);
  await tester.tap(qa(key));
  await settle(tester);
}

final _states = [
  const _State('filled', StatsScenario(), scales: [1.0, 2.0]),
  const _State('filled_long', StatsScenario(), tall: true),
  _State('small_sample', StatsScenario(bundle: sampleBundle(small: true))),
  _State(
    'offline',
    StatsScenario(bundle: sampleBundle(cached: true), online: false),
  ),
  _State('empty', StatsScenario(bundle: sampleBundle(empty: true))),
  const _State('loading', StatsScenario(loading: true)),
  const _State('error', StatsScenario(fail: true)),
  _State(
    'data_sheet',
    const StatsScenario(),
    prepare: (t) => _tap(t, StatsKeys.data('phenology')),
    scales: const [1.0, 2.0],
  ),
  _State(
    'filter_sheet',
    const StatsScenario(),
    prepare: (t) => _tap(t, StatsKeys.filterArea),
  ),
];

void main() {
  setUpAll(loadBundledFonts);

  for (final state in _states) {
    for (final mode in SbMode.values) {
      for (final scale in state.scales) {
        final name =
            'stats_${state.name}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          final db = memoryDatabase();
          addTearDown(db.close);
          final size = state.tall ? const Size(412, 4500) : const Size(412, 892);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('boundary'),
              child: statsApp(mode, scale, state.scenario, db: db, size: size),
            ),
          );
          await settle(tester);
          await state.prepare?.call(tester);
          await settle(tester);
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(const ValueKey('boundary')),
            matchesGoldenFile('goldens/$name.png'),
          );
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 10));
        }, skip: !Platform.isLinux);
      }
    }
  }
}
