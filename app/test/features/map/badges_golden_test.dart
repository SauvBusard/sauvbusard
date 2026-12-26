import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/reference/codes.dart' as codes;
import 'package:sauvbusard/core/ui/ui.dart';

import 'package:sauvbusard/features/map/map_cluster.dart';

import '../../core/ui/ui_test_support.dart';

const _plan = Color(0xFFDDE6D3);
const _photo = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF3B4A2C), Color(0xFF6B6A45), Color(0xFF2A3A24)],
);

Widget _row(List<Widget> pins) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 10),
  child: Wrap(
    spacing: 10,
    runSpacing: 10,
    children: [
      for (final p in pins)
        SizedBox(width: 48, height: 48, child: Center(child: p)),
    ],
  ),
);

Widget _sheet(bool photo) => SizedBox(
  height: 560,
  child: DecoratedBox(
    decoration: BoxDecoration(
      color: photo ? null : _plan,
      gradient: photo ? _photo : null,
    ),
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          _row([for (final s in codes.species) SbSpeciesBadge(species: s)]),
          _row([
            const SbSpeciesBadge(species: 'pygargus', own: true),
            const SbSpeciesBadge(species: 'cyaneus', unsynced: true),
            const SbClusterBubble(
              count: 12,
              distribution: {'pygargus': 7, 'cyaneus': 3, 'aeruginosus': 2},
            ),
            const SbClusterBubble(count: 3, distribution: {'macrourus': 3}),
          ]),
          _row([
            for (final s in codes.nestStatuses)
              SbNestBadge(status: s, species: 'pygargus'),
          ]),
          _row([
            for (final s in codes.species) SbMapGlyph(species: s),
            const SbMapGlyph(species: 'pygargus', own: true),
            const SbMapGlyph(species: 'cyaneus', unsynced: true),
          ]),
          _row([
            for (final s in codes.nestStatuses)
              SbMapGlyph(species: 'pygargus', nestStatus: s),
            const MapClusterBubble(
              count: 4,
              distribution: {'pygargus': 3, 'cyaneus': 1},
              nests: 1,
            ),
          ]),
        ],
      ),
    ),
  ),
);

void main() {
  setUpAll(loadBundledFonts);

  for (final mode in SbMode.values) {
    for (final photo in [false, true]) {
      for (final scale in [1.0, 2.0]) {
        final name =
            'badges_${photo ? 'photo' : 'plan'}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          await pumpHarness(
            tester,
            _sheet(photo),
            mode: mode,
            scale: scale,
            boundaryKey: const ValueKey('boundary'),
          );
          await expectLater(
            find.byKey(const ValueKey('boundary')),
            matchesGoldenFile('goldens/$name.png'),
          );
        }, skip: !Platform.isLinux);
      }
    }
  }
}
