import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show AsyncData, AsyncLoading, AsyncValue;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/features/map/join_screen.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/map_keys.dart';
import 'package:sauvbusard/features/map/map_models.dart';

import '../../core/ui/ui_test_support.dart';
import 'map_golden_support.dart';
import 'map_test_support.dart';

typedef _Prepare = Future<void> Function(WidgetTester tester);

class _State {
  const _State(
    this.name,
    this.scenario, {
    this.prepare,
    this.scales = const [1.0],
  });

  final String name;
  final MapScenario scenario;
  final _Prepare? prepare;
  final List<double> scales;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(qa(key));
  await settle(tester);
}

final _states = [
  _State('filled', const MapScenario(), scales: const [1.0, 2.0]),
  _State(
    'legend',
    const MapScenario(),
    prepare: (t) => _tap(t, MapKeys.legendToggle),
    scales: const [1.0, 2.0],
  ),
  _State(
    'layers_sheet',
    const MapScenario(),
    prepare: (t) => _tap(t, MapKeys.layers),
    scales: const [1.0, 2.0],
  ),
  _State(
    'popup_observation',
    const MapScenario(),
    prepare: (t) => _tap(t, MapKeys.marker('OWN')),
  ),
  _State(
    'popup_blurred_nest',
    const MapScenario(),
    prepare: (t) => _tap(t, MapKeys.marker('N4')),
  ),
  _State(
    'stack_sheet',
    const MapScenario(),
    prepare: (t) => _tap(t, MapKeys.marker('stack.S1')),
  ),
  _State(
    'cache_notice',
    MapScenario(data: sampleData(fromCache: true), online: false),
  ),
  _State(
    'offline_empty',
    MapScenario(data: MapData(fromCache: true), online: false),
  ),
  const _State('empty', MapScenario(data: MapData())),
  const _State('loading', MapScenario(data: MapData(), loading: true)),
];

void main() {
  setUpAll(loadBundledFonts);

  for (final state in _states) {
    for (final mode in SbMode.values) {
      for (final scale in state.scales) {
        final name =
            'map_${state.name}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          final db = memoryDatabase();
          addTearDown(db.close);
          tester.view.physicalSize = const Size(412, 892);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('boundary'),
              child: mapApp(mode, scale, state.scenario, db: db),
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

  final joinStates = <String, (AsyncValue<JoinTarget?>, GeoFix?)>{
    'ready': (
      AsyncData(
        JoinTarget(
          lat: 48.70,
          lon: 5.92,
          species: 'pygargus',
          joinable: true,
          observedAt: DateTime.utc(2026, 6, 1, 8, 15),
        ),
      ),
      const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 8),
    ),
    'locating': (
      AsyncData(
        JoinTarget(
          lat: 48.70,
          lon: 5.92,
          species: 'cyaneus',
          joinable: true,
          observedAt: DateTime.utc(2026, 6, 1, 8, 15),
        ),
      ),
      null,
    ),
    'blurred': (
      AsyncData(
        JoinTarget(
          lat: 48.70,
          lon: 5.92,
          species: 'pygargus',
          joinable: false,
          observedAt: DateTime.utc(2026, 6, 1, 8, 15),
        ),
      ),
      null,
    ),
    'not_found': (const AsyncData(null), null),
    'loading': (const AsyncLoading(), null),
  };
  for (final entry in joinStates.entries) {
    for (final mode in SbMode.values) {
      for (final scale in entry.key == 'ready' ? [1.0, 2.0] : [1.0]) {
        final name =
            'join_${entry.key}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          final db = memoryDatabase();
          addTearDown(db.close);
          tester.view.physicalSize = const Size(412, 892);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('boundary'),
              child: joinApp(
                mode,
                scale,
                db: db,
                target: entry.value.$1,
                position: entry.value.$2,
              ),
            ),
          );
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
