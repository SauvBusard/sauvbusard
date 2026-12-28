import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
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

  testWidgets('visit form saves steppers, notes and shows a toast', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final draft = NestDraft.blank('nest-1', 2026)
      ..lat = 48.68
      ..lon = 5.89;
    await db.nestsDao.saveNest(
      draft.toCompanion(
        now: DateTime.utc(2026, 6, 15),
        createdAt: DateTime.utc(2026, 6, 15),
      ),
      now: DateTime.utc(2026, 6, 15),
    );
    await FeatureApp(db, _offline).open(tester, '/nests/nest-1/visits/new');

    expect(qa(NestsKeys.visitScreen), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.byType(SbPickerField), findsOneWidget);

    await tester.tap(qa('${NestsKeys.visitEggsSeen}.inc'));
    await tester.tap(qa('${NestsKeys.visitEggsSeen}.inc'));
    await tester.pump();
    await tester.tap(qa('${NestsKeys.visitChicksSeen}.inc'));
    await tester.pump();
    await tester.enterText(qa(NestsKeys.visitNotes), 'Couvaison en cours');
    await tester.pump();
    await tester.tap(qa(NestsKeys.visitSave));
    await settle(tester);

    final row = (await db.select(db.nestVisits).get()).single;
    expect(row.eggsSeen, 2);
    expect(row.chicksSeen, 1);
    expect(row.notes, 'Couvaison en cours');
    expect(find.text('Visite enregistrée'), findsOneWidget);
    await disposeApp(tester);
  });

  Future<void> open(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final draft = NestDraft.blank('nest-1', 2026)
      ..lat = 48.68
      ..lon = 5.89;
    await db.nestsDao.saveNest(
      draft.toCompanion(
        now: DateTime.utc(2026, 6, 15),
        createdAt: DateTime.utc(2026, 6, 15),
      ),
      now: DateTime.utc(2026, 6, 15),
    );
    await FeatureApp(db, _offline).open(tester, '/nests/nest-1/visits/new');
  }

  testWidgets(
    'implausible counts warn without blocking and the date is marked as default',
    (tester) async {
      await open(tester);
      expect(find.textContaining('(par défaut)'), findsOneWidget);
      await tester.enterText(qa(NestsKeys.visitEggsSeen), '7');
      await tester.pump();
      expect(qa('${NestsKeys.visitEggsSeen}.warning'), findsOneWidget);
      await tester.enterText(qa(NestsKeys.visitChicksSeen), '9');
      await tester.pump();
      expect(
        find.text('Plus de poussins que d\'œufs : vérifiez'),
        findsOneWidget,
      );
      await tester.tap(qa(NestsKeys.visitSave));
      await settle(tester);
      expect((await db.select(db.nestVisits).get()).single.eggsSeen, 7);
      await disposeApp(tester);
    },
  );

  testWidgets('a new visit left half done is resumed and can be abandoned', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(qa(NestsKeys.visitNotes), 'Couvaison en cours');
    await tester.pump();
    final container = FeatureApp(db, _offline).container(tester);
    container.read(routerProvider).go('/nests/nest-1');
    await settle(tester);
    container.read(routerProvider).go('/nests/nest-1/visits/new');
    await settle(tester);
    expect(qa(NestsKeys.draftNotice), findsOneWidget);
    expect(find.text('Visite en cours reprise'), findsOneWidget);
    expect(find.text('Couvaison en cours'), findsOneWidget);
    await tester.tap(qa(NestsKeys.draftDiscard));
    await settle(tester);
    await tester.tap(qa(NestsKeys.draftDiscardConfirm));
    await settle(tester);
    expect(qa(NestsKeys.draftNotice), findsNothing);
    expect(find.text('Couvaison en cours'), findsNothing);
    await disposeApp(tester);
  });
}
