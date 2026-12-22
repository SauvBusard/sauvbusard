import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/gallery.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'ui_test_support.dart';

void main() {
  setUpAll(loadBundledFonts);

  for (final group in galleryGroups) {
    for (final mode in SbMode.values) {
      for (final scale in [1.0, 2.0]) {
        final name = '${group.id}_${mode.name}_x${scale.toStringAsFixed(0)}';
        testWidgets('golden $name', (tester) async {
          final key = GlobalKey();
          await pumpHarness(
            tester,
            Builder(builder: group.builder),
            mode: mode,
            scale: scale,
            boundaryKey: key,
          );
          expect(tester.takeException(), isNull);
          await expectLater(
            find.byKey(key),
            matchesGoldenFile('goldens/$name.png'),
          );
        }, skip: !Platform.isLinux);
      }
    }
  }
}
