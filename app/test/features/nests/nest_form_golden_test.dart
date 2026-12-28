import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/nest_draft.dart';
import 'package:sauvbusard/features/nests/nest_form_screen.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';
import '../../support/feature_app.dart' show qa;
import 'forms_golden_support.dart';

final _now = DateTime.utc(2026, 6, 15);

NestDraft _filled(String id, {String eggs = '4', int year = 2026}) => NestDraft(
      id: id,
      seasonYear: year,
      status: 'protected',
      species: 'pygargus',
    )
      ..lat = 48.68
      ..lon = 5.89
      ..localCode = 'A-01'
      ..communeInsee = '54528'
      ..lieuDit = 'Le Grand Champ'
      ..habitat = 'BLE'
      ..pairFoundOn = '2026-05-28'
      ..nestFoundOn = '2026-06-02'
      ..firstVisitOn = '2026-06-03'
      ..layingEstimatedOn = '2026-05-10'
      ..droneUsed = true
      ..droneFlights = '2'
      ..eggsCount = eggs
      ..layingCode = 'OBS'
      ..chicksMax = '3'
      ..fledgedBeforeHarvest = '2'
      ..protectionMethod = 'CAG'
      ..stakes = true
      ..protectionInstalledOn = '2026-06-10'
      ..moves = ['15', '20']
      ..maleIdentity = 'ringed'
      ..maleTagCode = 'AB12'
      ..femaleIdentity = 'unknown'
      ..farmerAgreement = 'yes'
      ..farmerContactedOn = '2026-06-05'
      ..farmerContact = 'Agriculteur Fictif, 00 00 00 00 00'
      ..remarks = 'Nid dans un blé tardif, accès par le chemin nord.';

Future<void> _store(AppDatabase db, NestDraft draft) => db.nestsDao.saveNest(
      draft.toCompanion(now: _now, createdAt: _now),
      now: _now,
    );

void main() {
  setUpAll(loadBundledFonts);
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> shoot(
    WidgetTester tester,
    String name,
    Widget screen, {
    required SbMode mode,
    required double scale,
    double height = 892,
    Future<void> Function()? after,
  }) async {
    final key = GlobalKey();
    await pumpScreen(tester, db, screen, mode: mode, scale: scale, boundary: key, height: height);
    await after?.call();
    expect(tester.takeException(), isNull);
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  for (final mode in SbMode.values) {
    for (final scale in [1.0, 2.0]) {
      final suffix = '${mode.name}_x${scale.toStringAsFixed(0)}';

      testWidgets('form new $suffix', (tester) async {
        await shoot(tester, 'form_new_$suffix', const NestFormScreen(), mode: mode, scale: scale);
      }, skip: !Platform.isLinux);

      testWidgets('form warning $suffix', (tester) async {
        await _store(db, _filled('n1', eggs: '12'));
        await shoot(
          tester,
          'form_warning_$suffix',
          const NestFormScreen(editId: 'n1'),
          mode: mode,
          scale: scale,
          after: () async {
            await tester.tap(qa(NestsKeys.formJump('laying')));
            for (var i = 0; i < 10; i++) {
              await tester.pump(const Duration(milliseconds: 100));
            }
          },
        );
      }, skip: !Platform.isLinux);

      testWidgets('form error $suffix', (tester) async {
        await _store(db, _filled('n1', year: 1800));
        await shoot(
          tester,
          'form_error_$suffix',
          const NestFormScreen(editId: 'n1'),
          mode: mode,
          scale: scale,
        );
      }, skip: !Platform.isLinux);
    }

    testWidgets('form filled ${mode.name}', (tester) async {
      await _store(db, _filled('n1'));
      await shoot(
        tester,
        'form_filled_${mode.name}_x1',
        const NestFormScreen(editId: 'n1'),
        mode: mode,
        scale: 1,
        height: 6400,
      );
    }, skip: !Platform.isLinux);
  }

  for (final mode in SbMode.values) {
    testWidgets('form filled ${mode.name} x2', (tester) async {
      await _store(db, _filled('n1'));
      await shoot(
        tester,
        'form_filled_${mode.name}_x2',
        const NestFormScreen(editId: 'n1'),
        mode: mode,
        scale: 2,
        height: 12500,
      );
    }, skip: !Platform.isLinux);
  }
}
