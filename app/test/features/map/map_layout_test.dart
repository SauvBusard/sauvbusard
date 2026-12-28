import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/map_cluster.dart';
import 'package:sauvbusard/features/map/map_keys.dart';

import '../../core/ui/ui_test_support.dart';
import 'map_golden_support.dart';
import 'map_test_support.dart';

void main() {
  setUpAll(loadBundledFonts);

  for (final size in const [Size(360, 640), Size(320, 640), Size(412, 892)]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        'filter card never reaches the right control column on ${size.width.toInt()}x${size.height.toInt()} x$scale',
        (tester) async {
          final db = memoryDatabase();
          addTearDown(db.close);
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            mapApp(SbMode.light, scale, const MapScenario(), db: db),
          );
          await settle(tester);
          expect(tester.takeException(), isNull);
          final pill = tester.getRect(qa(MapKeys.legendToggle));
          final column = tester
              .getRect(qa(MapKeys.layersQuick))
              .expandToInclude(tester.getRect(qa(MapKeys.myLocation)));
          expect(pill.overlaps(column), isFalse, reason: '$pill vs $column');
          expect(column.left - pill.right, greaterThanOrEqualTo(12));
          expect(column.right, lessThanOrEqualTo(size.width));
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 10));
        },
      );
    }
  }

  for (final mode in const [SbMode.light, SbMode.sun]) {
    testWidgets('dense map never overlaps two bubbles or markers in ${mode.name}', (
      tester,
    ) async {
      final db = memoryDatabase();
      addTearDown(db.close);
      tester.view.physicalSize = const Size(412, 892);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        mapApp(mode, 1, MapScenario(data: denseData()), db: db),
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      final bubbles = find.byType(MapClusterBubble);
      final singles = find.byWidgetPredicate((w) {
        final key = w.key;
        return key is ValueKey<String> &&
            key.value.startsWith('map.marker.') &&
            !key.value.startsWith('map.marker.stack.');
      });
      final rects = [
        for (final e in bubbles.evaluate()) tester.getRect(find.byWidget(e.widget)),
        for (final e in singles.evaluate()) tester.getRect(find.byWidget(e.widget)),
      ];
      expect(bubbles, findsWidgets);
      expect(rects.length, greaterThan(10));
      for (var i = 0; i < rects.length; i++) {
        for (var j = i + 1; j < rects.length; j++) {
          final gap = (rects[i].center - rects[j].center).distance;
          expect(
            gap,
            greaterThanOrEqualTo((rects[i].width + rects[j].width) / 2),
            reason: '${rects[i]} vs ${rects[j]}',
          );
        }
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(milliseconds: 10));
    });
  }
}
