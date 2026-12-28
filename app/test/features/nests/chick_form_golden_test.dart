import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/chick_form_screen.dart';
import 'package:sauvbusard/features/nests/nest_draft.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';
import '../../support/feature_app.dart' show qa;
import 'forms_golden_support.dart';

final _now = DateTime.utc(2026, 6, 15);

void main() {
  setUpAll(loadBundledFonts);
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> shoot(
    WidgetTester tester,
    String name, {
    required SbMode mode,
    required double scale,
    String species = 'pygargus',
    String? wing,
    String? weight,
    String ring = 'FRP-0100',
    String? expectText,
  }) async {
    final draft = NestDraft.blank('n1', 2026)
      ..species = species
      ..lat = 48.68
      ..lon = 5.89;
    await db.nestsDao.saveNest(draft.toCompanion(now: _now, createdAt: _now), now: _now);
    final key = GlobalKey();
    await pumpScreen(
      tester,
      db,
      const ChickFormScreen(nestId: 'n1'),
      mode: mode,
      scale: scale,
      boundary: key,
      height: scale > 1 ? 1900 : 892,
    );
    Future<void> enter(String k, String v) async {
      await tester.enterText(qa(k), v);
      await tester.pump();
    }

    if (ring.isNotEmpty) await enter(NestsKeys.chickRingNumber, ring);
    if (weight != null) await enter(NestsKeys.chickWeightG, weight);
    if (wing != null) await enter(NestsKeys.chickWingMm, wing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    if (expectText != null) expect(find.textContaining(expectText), findsWidgets);
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  for (final mode in SbMode.values) {
    for (final scale in [1.0, 2.0]) {
      final suffix = '${mode.name}_x${scale.toStringAsFixed(0)}';
      testWidgets('chick empty $suffix', (tester) async {
        await shoot(tester, 'chick_empty_$suffix', mode: mode, scale: scale, ring: '');
      }, skip: !Platform.isLinux);
      testWidgets('chick in table $suffix', (tester) async {
        await shoot(tester, 'chick_table_$suffix',
            mode: mode, scale: scale, wing: '98', weight: '250');
      }, skip: !Platform.isLinux);
      testWidgets('chick out of table $suffix', (tester) async {
        await shoot(tester, 'chick_out_$suffix', mode: mode, scale: scale, wing: '300');
      }, skip: !Platform.isLinux);
    }
    final suffix = '${mode.name}_x1';
    testWidgets('chick unknown species $suffix', (tester) async {
      await shoot(tester, 'chick_species_$suffix',
          mode: mode, scale: 1, species: 'unknown', wing: '98');
    }, skip: !Platform.isLinux);
    testWidgets('chick error $suffix', (tester) async {
      await shoot(tester, 'chick_error_$suffix',
          mode: mode,
          scale: 1,
          wing: '98',
          ring: 'FRP-${'0123456789' * 4}',
          expectText: '32 caractères maximum');
    }, skip: !Platform.isLinux);
  }
}
