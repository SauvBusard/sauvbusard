import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/nest_draft.dart';
import 'package:sauvbusard/features/nests/visit_form_screen.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';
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
    double scale = 1,
    DateTime? visitedAt,
    int eggs = 4,
    String notes = '',
  }) async {
    final draft = NestDraft.blank('n1', 2026)
      ..lat = 48.68
      ..lon = 5.89;
    await db.nestsDao.saveNest(draft.toCompanion(now: _now, createdAt: _now), now: _now);
    String? visitId;
    if (visitedAt != null) {
      visitId = 'v1';
      await db.nestsDao.saveVisit(
        NestVisitsCompanion(
          id: const Value('v1'),
          nestId: const Value('n1'),
          createdAt: Value(_now),
          updatedAt: Value(_now),
          visitedAt: Value(visitedAt),
          eggsSeen: Value(eggs),
          chicksSeen: const Value(0),
          notes: Value(notes.isEmpty ? null : notes),
        ),
        now: _now,
      );
    }
    final key = GlobalKey();
    await pumpScreen(
      tester,
      db,
      VisitFormScreen(nestId: 'n1', visitId: visitId),
      mode: mode,
      scale: scale,
      boundary: key,
    );
    expect(tester.takeException(), isNull);
    await expectLater(find.byKey(key), matchesGoldenFile('goldens/$name.png'));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 10));
  }

  for (final mode in SbMode.values) {
    testWidgets('visit new ${mode.name}', (tester) async {
      await shoot(tester, 'visit_new_${mode.name}_x1', mode: mode);
    }, skip: !Platform.isLinux);
    testWidgets('visit filled ${mode.name}', (tester) async {
      await shoot(
        tester,
        'visit_filled_${mode.name}_x1',
        mode: mode,
        visitedAt: DateTime(2026, 6, 14, 10),
        notes: 'Couvaison en cours, femelle posée sur le nid.',
      );
    }, skip: !Platform.isLinux);
    testWidgets('visit error ${mode.name}', (tester) async {
      await shoot(
        tester,
        'visit_error_${mode.name}_x1',
        mode: mode,
        visitedAt: DateTime(2027, 1, 14, 10),
      );
    }, skip: !Platform.isLinux);
    testWidgets('visit new ${mode.name} x2', (tester) async {
      await shoot(tester, 'visit_new_${mode.name}_x2', mode: mode, scale: 2);
    }, skip: !Platform.isLinux);
  }
}
