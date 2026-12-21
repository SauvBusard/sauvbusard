import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'ui_test_support.dart';

void main() {
  setUpAll(loadBundledFonts);

  for (final mode in SbMode.values) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('long title is never ellipsized next to a chip (${mode.name} x$scale)', (tester) async {
        await pumpHarness(
          tester,
          SbAppBar(
            title: 'Nouvelle observation',
            leading: SbLeading.close,
            actions: [
              Container(width: 100, height: 40, color: const Color(0xFFCCCCCC)),
              const SizedBox(width: 4),
            ],
          ),
          mode: mode,
          scale: scale,
        );
        final paragraph = tester.renderObject<RenderParagraph>(find.text('Nouvelle observation'));
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
