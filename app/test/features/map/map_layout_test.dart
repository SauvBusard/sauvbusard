import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';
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
          final layers = tester.getRect(qa(MapKeys.layers));
          expect(layers.right, lessThanOrEqualTo(size.width));
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(milliseconds: 10));
        },
      );
    }
  }
}
