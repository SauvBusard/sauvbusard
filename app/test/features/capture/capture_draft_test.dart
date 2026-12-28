import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show DatePickerDialog;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/capture/capture_controller.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';

Finder _qa(String key) => find.byKey(ValueKey<String>(key));

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 892);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_qa(key));
  await _settle(tester);
}

Future<void> _open(WidgetTester tester) async {
  await _tap(tester, CaptureKeys.fab);
  expect(_qa(CaptureKeys.screen), findsOneWidget);
}

void main() {
  late AppDatabase db;

  setUpAll(loadBundledFonts);
  setUp(() => db = memoryDatabase());

  testWidgets(
    'closing with the cross keeps the draft and Abandonner clears it',
    (tester) async {
      _phone(tester);
      await tester.pumpWidget(testApp(db));
      await _settle(tester);
      await _open(tester);
      expect(_qa(CaptureKeys.draftNotice), findsNothing);

      await tester.enterText(_qa(CaptureKeys.notes), 'Brouillon');
      await _tap(tester, CaptureKeys.close);
      expect(_qa(CaptureKeys.screen), findsNothing);

      await _open(tester);
      expect(_qa(CaptureKeys.draftNotice), findsOneWidget);
      expect(find.text('Observation en cours reprise'), findsOneWidget);
      expect(find.text('Brouillon'), findsOneWidget);

      await _tap(tester, CaptureKeys.draftDiscard);
      expect(find.text('Abandonner cette observation ?'), findsOneWidget);
      await _tap(tester, CaptureKeys.draftKeep);
      expect(find.text('Brouillon'), findsOneWidget);
      expect(_qa(CaptureKeys.draftNotice), findsOneWidget);

      await _tap(tester, CaptureKeys.draftDiscard);
      await _tap(tester, CaptureKeys.draftDiscardConfirm);
      expect(_qa(CaptureKeys.draftNotice), findsNothing);
      expect(find.text('Brouillon'), findsNothing);

      await _tap(tester, CaptureKeys.close);
      await _open(tester);
      expect(_qa(CaptureKeys.draftNotice), findsNothing);
      await _dispose(tester);
    },
  );

  testWidgets('an untouched form leaves no draft behind', (tester) async {
    _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    await _open(tester);
    await _tap(tester, CaptureKeys.close);
    await _open(tester);
    expect(_qa(CaptureKeys.draftNotice), findsNothing);
    await _dispose(tester);
  });

  testWidgets('saving ends the draft', (tester) async {
    _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    await _open(tester);
    await tester.enterText(_qa(CaptureKeys.notes), 'Vu');
    await _tap(tester, CaptureKeys.save);
    expect(_qa(CaptureKeys.saved), findsOneWidget);
    await _open(tester);
    expect(_qa(CaptureKeys.draftNotice), findsNothing);
    expect(find.text('Vu'), findsNothing);
    await _dispose(tester);
  });

  testWidgets(
    'a future date turns the chip red and the reason opens the picker',
    (tester) async {
      _phone(tester);
      await tester.pumpWidget(
        testApp(
          db,
          overrides: [
            clockProvider.overrideWithValue(
              FixedClock(DateTime(2026, 6, 15, 10)),
            ),
          ],
        ),
      );
      await _settle(tester);
      await _open(tester);
      final container = ProviderScope.containerOf(
        tester.element(_qa(CaptureKeys.screen)),
      );
      container
          .read(captureFormProvider(null).notifier)
          .setObservedAt(DateTime(2026, 7, 1, 10));
      await _settle(tester);

      final label = find.descendant(
        of: _qa(CaptureKeys.datetime),
        matching: find.byType(Text),
      );
      expect(tester.widget<Text>(label.first).data, '1er juil. 10:00');
      expect(find.text('Nouvelle observation'), findsOneWidget);
      expect(
        tester.widget<Text>(label.first).style?.color,
        isNot(equals(null)),
      );
      expect(
        tester.getSemantics(_qa(CaptureKeys.datetime)).label,
        contains('La date ne peut pas être dans le futur'),
      );

      await _tap(tester, CaptureKeys.validationError);
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await _dispose(tester);
    },
  );

  testWidgets('the long press fills a starting point that closing does not keep', (tester) async {
    _phone(tester);
    await tester.pumpWidget(testApp(db));
    await _settle(tester);
    await _open(tester);
    await _tap(tester, 'capture.species.option.cyaneus');
    await _tap(tester, CaptureKeys.save);

    await tester.longPress(_qa(CaptureKeys.fab));
    await _settle(tester);
    expect(find.text('Espèce · Busard Saint-Martin'), findsOneWidget);
    await _tap(tester, CaptureKeys.close);

    await _open(tester);
    expect(_qa(CaptureKeys.draftNotice), findsNothing);
    final container = ProviderScope.containerOf(tester.element(_qa(CaptureKeys.screen)));
    expect(container.read(captureFormProvider(null)).isChosen(CaptureFormState.choiceSex), isFalse);
    await _dispose(tester);
  });
}
