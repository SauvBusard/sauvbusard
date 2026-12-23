import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/field_days/field_day_card.dart';
import 'package:sauvbusard/features/field_days/field_day_estimate.dart';
import 'package:sauvbusard/features/field_days/field_day_form_screen.dart';
import 'package:sauvbusard/features/field_days/field_days_list_screen.dart';
import 'package:sauvbusard/features/field_days/field_days_providers.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';
import '../nests/forms_golden_support.dart';
import 'field_days_support.dart';

void main() {
  setUpAll(loadBundledFonts);
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> shoot(WidgetTester tester, String name, Widget screen, SbMode mode) async {
    final key = GlobalKey();
    await pumpScreen(tester, db, screen, mode: mode, scale: 1, boundary: key);
    expect(tester.takeException(), isNull);
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  for (final mode in SbMode.values) {
    testWidgets('list ${mode.name}', (tester) async {
      await addDay(db, 'd1', '2026-06-14', km: 52, minutes: 270);
      await addDay(db, 'd2', '2026-06-10', km: 30, minutes: 120, mode: 'carpool_passenger');
      await addDay(db, 'd3', '2026-06-02', km: 18, minutes: 90, mode: 'bike');
      await addDay(db, 'd4', '2025-09-01', km: 10, syncError: 'field_day_exists');
      await shoot(tester, 'list_${mode.name}_x1', const FieldDaysListScreen(), mode);
    }, skip: !Platform.isLinux);

    testWidgets('list empty ${mode.name}', (tester) async {
      await shoot(tester, 'list_empty_${mode.name}_x1', const FieldDaysListScreen(), mode);
    }, skip: !Platform.isLinux);

    testWidgets('form ${mode.name}', (tester) async {
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      await addObservation(db, 'o2', DateTime(2026, 6, 15, 9), lat: 48.70, lon: 5.95);
      await shoot(
        tester,
        'form_${mode.name}_x1',
        const FieldDayFormScreen(initialDay: '2026-06-15'),
        mode,
      );
    }, skip: !Platform.isLinux);

    testWidgets('card ${mode.name}', (tester) async {
      final card = FieldDayCardState(
        day: '2026-06-15',
        entries: 2,
        estimate: const FieldDayEstimate(km: 47, partial: false, points: 2),
      );
      final key = GlobalKey();
      tester.view.physicalSize = const Size(412, 140);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: themeFor(mode),
          home: Scaffold(
            body: RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: const Color(0xFFB9C7A9),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: FieldDayCardView(card: card, onOpen: () {}, onDismiss: () {}),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await expectLater(find.byKey(key), matchesGoldenFile('goldens/card_${mode.name}_x1.png'));
    }, skip: !Platform.isLinux);
  }
}
