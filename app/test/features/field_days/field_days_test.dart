import 'package:drift/drift.dart' show Value;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/field_days/field_days_keys.dart';
import 'package:sauvbusard/features/field_days/field_days_providers.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'field_days_support.dart';

String _textOf(WidgetTester tester, String key) {
  final texts = find.descendant(of: qa(key), matching: find.byType(Text));
  return [for (final t in texts.evaluate()) (t.widget as Text).data ?? ''].join(' ');
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(
    find.descendant(of: qa(key), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> tall(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  test('a local edit at the same clock reading moves updated_at forward', () async {
    await addDay(db, 'd1', '2026-06-15');
    final stored = (await db.fieldDaysDao.byId('d1'))!;
    await db.fieldDaysDao.saveLocal(
      stored.toCompanion(false).copyWith(km: const Value(60), updatedAt: Value(fieldNow)),
      now: fieldNow,
    );
    final edited = (await db.fieldDaysDao.byId('d1'))!;
    expect(edited.km, 60);
    expect(edited.updatedAt.toUtc(), fieldNow.add(const Duration(milliseconds: 1)));
    await db.fieldDaysDao.softDelete('d1', fieldNow);
    final deleted = (await db.fieldDaysDao.byId('d1'))!;
    expect(deleted.updatedAt.toUtc(), fieldNow.add(const Duration(milliseconds: 2)));
  });

  group('map card', () {
    testWidgets('shows today saisies with the estimate and opens the form prefilled', (
      tester,
    ) async {
      await tall(tester);
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      await addObservation(db, 'o2', DateTime(2026, 6, 15, 9), lat: 48.70, lon: 5.95);
      await addObservation(db, 'o3', DateTime(2026, 6, 14, 9), lat: 48.9, lon: 6.3);
      final app = FeatureApp(db, offlineHandler, session: sessionWithHome());
      await app.open(tester, '/map');

      expect(qa(FieldDaysKeys.card), findsOneWidget);
      expect(
        _textOf(tester, FieldDaysKeys.card),
        contains('Journée de terrain du 15/06 : 2 saisies · estimation 14 km'),
      );

      await tester.tap(qa(FieldDaysKeys.cardOpen));
      await settle(tester);
      expect(qa(FieldDaysKeys.formScreen), findsOneWidget);
      expect(_textOf(tester, FieldDaysKeys.formDay), contains('15/06/2026'));
      await disposeApp(tester);
    });

    testWidgets('says partial without a home commune', (tester) async {
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      await addObservation(db, 'o2', DateTime(2026, 6, 15, 9), lat: 48.70, lon: 5.95);
      await FeatureApp(db, offlineHandler).open(tester, '/map');

      expect(
        _textOf(tester, FieldDaysKeys.card),
        contains('2 saisies · estimation partielle 6 km'),
      );
      await disposeApp(tester);
    });

    testWidgets('is hidden without a saisie today', (tester) async {
      await addObservation(db, 'o1', DateTime(2026, 6, 14, 8));
      await FeatureApp(db, offlineHandler).open(tester, '/map');

      expect(qa(FieldDaysKeys.card), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('is hidden once a field day exists today', (tester) async {
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      await addDay(db, 'd1', '2026-06-15');
      await FeatureApp(db, offlineHandler).open(tester, '/map');

      expect(qa(FieldDaysKeys.card), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('dismiss hides it for the day and is remembered', (tester) async {
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      final app = FeatureApp(db, offlineHandler);
      await app.open(tester, '/map');
      expect(qa(FieldDaysKeys.card), findsOneWidget);

      await tester.tap(qa(FieldDaysKeys.cardDismiss));
      await settle(tester);

      expect(qa(FieldDaysKeys.card), findsNothing);
      expect(await db.kvDao.pref(prefFieldDayCardDismissed), '2026-06-15');
      await disposeApp(tester);
    });

    testWidgets('a dismissal from another day does not hide today', (tester) async {
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      await db.kvDao.setPref(prefFieldDayCardDismissed, '2026-06-14');
      await FeatureApp(db, offlineHandler).open(tester, '/map');

      expect(qa(FieldDaysKeys.card), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('list', () {
    testWidgets('shows rows, season totals and excludes passenger km', (tester) async {
      await tall(tester);
      await addDay(db, 'd1', '2026-06-14', km: 52, minutes: 270);
      await addDay(db, 'd2', '2026-06-10', km: 30, minutes: 120, mode: 'carpool_passenger');
      await addDay(db, 'd3', '2025-09-01', km: 10, mode: 'bike');
      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days');

      expect(qa(FieldDaysKeys.listScreen), findsOneWidget);
      expect(qa(FieldDaysKeys.row('2026-06-14')), findsOneWidget);
      expect(qa(FieldDaysKeys.row('2026-06-10')), findsOneWidget);
      expect(_textOf(tester, FieldDaysKeys.season(2026)), '2026 : 2 journées · 52 km · 6,5 h');
      expect(_textOf(tester, FieldDaysKeys.season(2025)), '2025 : 1 journée · 10 km · 0 h');
      expect(_textOf(tester, FieldDaysKeys.row('2026-06-10')), contains('non comptés (passager)'));
      expect(_textOf(tester, FieldDaysKeys.status), 'Statut : bénévole');
      await disposeApp(tester);
    });

    testWidgets('empty state and add button', (tester) async {
      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days');

      expect(_textOf(tester, FieldDaysKeys.empty), contains('Aucune journée de terrain.'));
      await tester.tap(qa(FieldDaysKeys.add));
      await settle(tester);
      expect(qa(FieldDaysKeys.formScreen), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('a duplicate refused by the server shows its error', (tester) async {
      await tall(tester);
      await addDay(db, 'd1', '2026-06-14', syncError: 'field_day_exists');
      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days');

      expect(find.textContaining('existe déjà à cette date'), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('form', () {
    testWidgets('refuses a date that already has a day', (tester) async {
      await tall(tester);
      await addDay(db, 'd1', '2026-06-15');
      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days/new');

      expect(
        _textOf(tester, FieldDaysKeys.formError),
        'Vous avez déjà une journée le 15/06/2026.',
      );
      await tester.tap(qa(FieldDaysKeys.formSave));
      await settle(tester);
      expect(await db.select(db.fieldDays).get(), hasLength(1));
      await disposeApp(tester);
    });

    testWidgets('use estimate copies it into km and saves offline with an outbox entry', (
      tester,
    ) async {
      await tall(tester);
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      await addObservation(db, 'o2', DateTime(2026, 6, 15, 9), lat: 48.70, lon: 5.95);
      await FeatureApp(
        db,
        offlineHandler,
        session: sessionWithHome(),
      ).open(tester, '/settings/field-days/new');

      expect(
        _textOf(tester, FieldDaysKeys.formEstimate),
        'Estimation : 14 km — Corrigez avec votre compteur',
      );
      await tester.tap(qa(FieldDaysKeys.formUseEstimate));
      await tester.pump();
      await _type(tester, FieldDaysKeys.formDuration, '4,5');
      await _type(tester, FieldDaysKeys.formNotes, 'Suivi des nichées');
      await tester.tap(qa(FieldDaysKeys.formSave));
      await settle(tester);

      final row = (await db.select(db.fieldDays).get()).single;
      expect(row.day, '2026-06-15');
      expect(row.km, 14);
      expect(row.durationMin, 270);
      expect(row.mode, 'car');
      expect(row.countedKm, 14);
      expect(row.notes, 'Suivi des nichées');
      expect(row.authorId, testUser.id);
      final queued = await db.outboxDao.pending();
      expect(queued.where((o) => o.entity == 'field_day' && o.entityId == row.id), hasLength(1));
      await disposeApp(tester);
    });

    testWidgets('partial wording without home commune; passenger help and zero counted km', (
      tester,
    ) async {
      await tall(tester);
      await addObservation(db, 'o1', DateTime(2026, 6, 15, 8));
      await addObservation(db, 'o2', DateTime(2026, 6, 15, 9), lat: 48.70, lon: 5.95);
      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days/new');

      expect(
        _textOf(tester, FieldDaysKeys.formEstimate),
        contains('estimation partielle (sans trajet aller-retour)'),
      );
      expect(qa(FieldDaysKeys.formPassengerHelp), findsNothing);
      await tester.tap(qa(FieldDaysKeys.formMode('carpool_passenger')));
      await tester.pump();
      expect(qa(FieldDaysKeys.formPassengerHelp), findsOneWidget);
      await _type(tester, FieldDaysKeys.formKm, '30');
      await tester.tap(qa(FieldDaysKeys.formSave));
      await settle(tester);

      final row = (await db.select(db.fieldDays).get()).single;
      expect(row.km, 30);
      expect(row.countedKm, 0);
      expect(row.mode, 'carpool_passenger');
      await disposeApp(tester);
    });

    testWidgets('rejects out of range km and hours', (tester) async {
      await tall(tester);
      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days/new');

      await _type(tester, FieldDaysKeys.formKm, '2001');
      expect(_textOf(tester, FieldDaysKeys.formError), contains('de 0 à 2000'));
      await _type(tester, FieldDaysKeys.formKm, '2000');
      await _type(tester, FieldDaysKeys.formDuration, '25');
      expect(_textOf(tester, FieldDaysKeys.formError), contains('entre 0 et 24 heures'));
      await _type(tester, FieldDaysKeys.formDuration, '24');
      expect(qa(FieldDaysKeys.formError), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('editing keeps the author and delete moves it to the trash', (tester) async {
      await tall(tester);
      await addDay(db, 'd1', '2026-06-14', km: 52, minutes: 270);
      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days/d1');

      expect(find.descendant(of: qa(FieldDaysKeys.formKm), matching: find.text('52')), findsOneWidget);
      await _type(tester, FieldDaysKeys.formKm, '60');
      await tester.tap(qa(FieldDaysKeys.formSave));
      await settle(tester);
      var row = (await db.fieldDaysDao.byId('d1'))!;
      expect(row.km, 60);
      expect(row.authorId, testUser.id);
      expect(await db.outboxDao.count(), 1);

      await FeatureApp(db, offlineHandler).open(tester, '/settings/field-days/d1');
      await tester.tap(qa(FieldDaysKeys.formDelete));
      await settle(tester);
      await tester.tap(qa(FieldDaysKeys.formDeleteConfirm));
      await settle(tester);
      row = (await db.fieldDaysDao.byId('d1'))!;
      expect(row.deletedAt, isNotNull);
      await disposeApp(tester);
    });
  });
}
