import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'ui_test_support.dart';

Finder _qa(String key) => find.byKey(ValueKey<String>(key));

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('app bar leading buttons carry a default key unless one is given', (tester) async {
    await pumpHarness(
      tester,
      Column(
        children: [
          SbAppBar(title: 'a', leading: SbLeading.back, onLeading: () {}),
          SbAppBar(title: 'b', leading: SbLeading.close, onLeading: () {}),
          SbAppBar(title: 'c', leading: SbLeading.back, onLeading: () {}, leadingQaKey: 'x.back'),
        ],
      ),
    );
    expect(_qa('shell.back'), findsOneWidget);
    expect(_qa('shell.close'), findsOneWidget);
    expect(_qa('x.back'), findsOneWidget);
  });

  testWidgets('text field error and picker clear button derive their keys from the field key', (tester) async {
    var cleared = false;
    await pumpHarness(
      tester,
      Column(
        children: [
          const SbTextField(qaKey: 'f.name', errorText: '10 caractères minimum'),
          SbPickerField(qaKey: 'f.date', value: '12/06', onTap: () {}, onClear: () => cleared = true),
        ],
      ),
    );
    expect(find.descendant(of: _qa('f.name.error'), matching: find.text('10 caractères minimum')), findsOneWidget);
    await tester.tap(_qa('f.date.clear'));
    expect(cleared, isTrue);
  });
}
