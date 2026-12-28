import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/chick_age_gauge.dart';
import 'package:sauvbusard/features/nests/nest_draft.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, String species) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final draft = NestDraft.blank('nest-1', 2026)
      ..species = species
      ..lat = 48.68
      ..lon = 5.89;
    final now = DateTime.utc(2026, 6, 15);
    await db.nestsDao.saveNest(
      draft.toCompanion(now: now, createdAt: now),
      now: now,
    );
    await FeatureApp(db, _offline).open(tester, '/nests/nest-1/chicks/new');
  }

  Future<void> wing(WidgetTester tester, String mm) async {
    await tester.enterText(qa(NestsKeys.chickWingMm), mm);
    await tester.pump();
  }

  ChickAgeGauge gauge(WidgetTester tester) =>
      tester.widget<ChickAgeGauge>(find.byType(ChickAgeGauge));

  testWidgets('wing in the table shows the age, the gauge and the source', (
    tester,
  ) async {
    await open(tester, 'pygargus');
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(ChickAgeGauge), findsNothing);
    expect(qa(NestsKeys.chickAgePreview), findsNothing);

    await wing(tester, '98');
    expect(qa(NestsKeys.chickAgePreview), findsOneWidget);
    expect(find.text('14 jours · né le 01/06/2026'), findsOneWidget);
    expect(find.text('Table CEBC Chizé, busard cendré'), findsOneWidget);
    expect(gauge(tester).ageDays, 14);
    expect(gauge(tester).outOfTable, isFalse);
    expect(gauge(tester).minDays, 8);
    expect(gauge(tester).maxDays, 32);
    await disposeApp(tester);
  });

  testWidgets('wing outside the table pins the gauge and warns', (
    tester,
  ) async {
    await open(tester, 'pygargus');
    await wing(tester, '400');
    expect(gauge(tester).outOfTable, isTrue);
    expect(gauge(tester).pinnedAtMax, isTrue);
    expect(find.text('Hors de la table (8 à 32 jours)'), findsOneWidget);
    await wing(tester, '5');
    expect(gauge(tester).outOfTable, isTrue);
    expect(gauge(tester).pinnedAtMax, isFalse);
    await disposeApp(tester);
  });

  testWidgets('unknown species shows the species and offers to set it', (
    tester,
  ) async {
    await open(tester, 'unknown');
    await wing(tester, '98');
    expect(find.byType(ChickAgeGauge), findsNothing);
    expect(find.textContaining('Espèce du nid'), findsOneWidget);
    expect(
      find.textContaining(
        'Âge estimé pour cendré, Saint-Martin et roseaux uniquement',
      ),
      findsOneWidget,
    );
    expect(qa(NestsKeys.chickSetSpecies), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('weight and wing of 0 are refused inline, save stays disabled', (
    tester,
  ) async {
    await open(tester, 'pygargus');
    await tester.enterText(qa(NestsKeys.chickWeightG), '0');
    await tester.pump();
    expect(find.text('Poids (g) : 1 minimum'), findsOneWidget);
    expect(qa(NestsKeys.chickValidationError), findsOneWidget);
    expect(
      tester
          .widget<SbButton>(find.widgetWithText(SbButton, 'Enregistrer'))
          .onPressed,
      isNull,
    );
    await tester.enterText(qa(NestsKeys.chickWeightG), '250');
    await tester.enterText(qa(NestsKeys.chickWingMm), '0');
    await tester.pump();
    expect(find.text('Aile pliée (mm) : 1 minimum'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a cleared wing is not saved', (tester) async {
    await open(tester, 'pygargus');
    await wing(tester, '9');
    await wing(tester, '');
    await tester.tap(qa(NestsKeys.chickSave));
    await settle(tester);
    expect((await db.select(db.nestChicks).get()).single.wingMm, isNull);
    await disposeApp(tester);
  });

  testWidgets('ring warns about ambiguous characters and duplicates', (
    tester,
  ) async {
    await open(tester, 'pygargus');
    await tester.enterText(qa(NestsKeys.chickRingNumber), 'frp-o100');
    await tester.pump();
    expect(
      find.textContaining('lettre O ressemble au chiffre 0'),
      findsOneWidget,
    );
    await tester.enterText(qa(NestsKeys.chickRingNumber), 'frp-0100');
    await tester.pump();
    expect(qa('${NestsKeys.chickRingNumber}.warning'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('defaults are marked until touched', (tester) async {
    await open(tester, 'pygargus');
    expect(find.textContaining('(par défaut)'), findsOneWidget);
    expect(find.byKey(sbDefaultBadgeKey), findsOneWidget);
    await tester.tap(qa('${NestsKeys.chickSex}.option.female'));
    await tester.pump();
    expect(find.byKey(sbDefaultBadgeKey), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('save and next keeps the date and suggests the next ring', (
    tester,
  ) async {
    await open(tester, 'pygargus');
    await tester.enterText(qa(NestsKeys.chickRingNumber), 'frp-0100');
    await wing(tester, '98');
    await tester.tap(qa(NestsKeys.chickSaveNext));
    await settle(tester);
    final row = (await db.select(db.nestChicks).get()).single;
    expect(row.ringNumber, 'FRP-0100');
    expect(qa(NestsKeys.chickScreen), findsOneWidget);
    expect(find.text('Poussin enregistré'), findsOneWidget);
    expect(find.text('FRP-0101'), findsOneWidget);
    expect(find.text('98'), findsNothing);
    await tester.enterText(qa(NestsKeys.chickRingNumber), 'frp-0100');
    await tester.pump();
    expect(find.textContaining('déjà utilisée'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a new chick left half done is resumed and can be abandoned', (
    tester,
  ) async {
    await open(tester, 'pygargus');
    await tester.enterText(qa(NestsKeys.chickRingNumber), 'frp-0100');
    await tester.pump();
    final app = FeatureApp(db, _offline);
    final container = app.container(tester);
    container.read(routerProvider).go('/nests/nest-1');
    await settle(tester);
    container.read(routerProvider).go('/nests/nest-1/chicks/new');
    await settle(tester);
    expect(qa(NestsKeys.draftNotice), findsOneWidget);
    expect(find.text('Poussin en cours repris'), findsOneWidget);
    expect(find.text('FRP-0100'), findsOneWidget);
    await tester.tap(qa(NestsKeys.draftDiscard));
    await settle(tester);
    await tester.tap(qa(NestsKeys.draftDiscardConfirm));
    await settle(tester);
    expect(qa(NestsKeys.draftNotice), findsNothing);
    expect(find.text('FRP-0100'), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('chick is saved with the estimated age', (tester) async {
    await open(tester, 'pygargus');
    await tester.enterText(qa(NestsKeys.chickRingNumber), 'frp-0100');
    await wing(tester, '98');
    await tester.tap(qa(NestsKeys.chickSave));
    await settle(tester);
    final row = (await db.select(db.nestChicks).get()).single;
    expect(row.ageDays, 14);
    expect(row.ringNumber, 'FRP-0100');
    expect(row.birthOn, '2026-06-01');
    await disposeApp(tester);
  });
}
