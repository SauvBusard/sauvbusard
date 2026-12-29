import 'package:flutter_map/flutter_map.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';

import '../map/map_test_support.dart';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await reveal(tester, key);
  await tester.enterText(qa(key), text);
  await tester.pump();
}

Future<void> _expectAction(WidgetTester tester, String text) async {
  await reveal(tester, NestsKeys.detailNextAction);
  final shown = tester
      .widget<Text>(
        find.descendant(
          of: qa(NestsKeys.detailNextAction),
          matching: find.byType(Text),
        ),
      )
      .data!;
  expect(shown, contains(text));
}

Future<void> _clearToast(WidgetTester tester) async {
  ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first)).clearSnackBars();
  for (var i = 0; i < 20 && find.byType(SnackBar).evaluate().isNotEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _choose(WidgetTester tester, String key, String option) async {
  await tapKey(tester, key);
  await tapKey(tester, '$key.option.$option');
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('nest lifecycle from creation to deletion', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _offline));
    await settle(tester);

    await tapKey(tester, 'shell.nav.nests');
    expect(qa(NestsKeys.empty), findsOneWidget);
    await tapKey(tester, NestsKeys.create);

    expect(find.text('Nid supposé'), findsOneWidget);
    expect(find.text('48.68000, 5.89000'), findsOneWidget);
    await reveal(tester, NestsKeys.formNestType);
    expect(
      find.textContaining('Couple cantonné', findRichText: true),
      findsWidgets,
    );
    expect(
      find.textContaining('Nid naturel', findRichText: true),
      findsWidgets,
    );

    await _choose(tester, NestsKeys.formSpecies, 'pygargus');
    await reveal(tester, NestsKeys.formCommune);
    await tapKey(tester, NestsKeys.formCommune);
    await tester.enterText(qa(NestsKeys.formCommuneSearch), 'toul');
    await tester.pump();
    await tapKey(tester, NestsKeys.formCommuneOption('54528'));
    await _enter(tester, NestsKeys.formLieuDit, 'Le Grand Champ');
    await _enter(tester, NestsKeys.formLocalCode, 'A-01');
    await _choose(tester, NestsKeys.formHabitat, 'BLE');
    await tapKey(tester, NestsKeys.formSave);

    expect(qa(NestsKeys.detailScreen), findsOneWidget);
    expect(find.text('Nid supposé'), findsWidgets);
    await _expectAction(tester, 'Passer au drone');
    await reveal(tester, NestsKeys.detailNationalCode);
    expect(find.text('26CP54528A'), findsOneWidget);
    expect(qa(NestsKeys.transition('located')), findsOneWidget);
    expect(qa(NestsKeys.transition('failed')), findsOneWidget);
    expect(qa(NestsKeys.transition('marked')), findsNothing);

    await tapKey(tester, NestsKeys.transition('located'));
    await tapKey(tester, NestsKeys.transitionConfirm);
    await _expectAction(tester, 'Poser un jalon');

    await _clearToast(tester);
    await tapKey(tester, NestsKeys.detailEdit);
    await _choose(tester, NestsKeys.formProtectionMethod, 'CAG');
    await tapKey(tester, NestsKeys.formMoveAdd);
    await tapKey(tester, NestsKeys.formMoveAdd);
    await _enter(tester, NestsKeys.formMove(0), '15');
    await _enter(tester, NestsKeys.formMove(1), '20');
    expect(find.text('Total : 35 m'), findsOneWidget);
    await tapKey(tester, NestsKeys.formSave);

    await tapKey(tester, NestsKeys.transition('marked'));
    await tapKey(tester, NestsKeys.transitionConfirm);
    await _expectAction(tester, 'Poser un enclos');
    await tapKey(tester, NestsKeys.transition('protected'));
    await tapKey(tester, NestsKeys.transitionConfirm);
    await _expectAction(tester, 'Contrôler régulièrement');

    await tapKey(tester, NestsKeys.visitAdd);
    await _enter(tester, NestsKeys.visitEggsSeen, '4');
    await _enter(tester, NestsKeys.visitChicksSeen, '0');
    await _enter(tester, NestsKeys.visitNotes, 'Tout va bien');
    await tapKey(tester, NestsKeys.visitSave);
    expect(qa(NestsKeys.visit(0)), findsOneWidget);
    expect(find.text('×4'), findsOneWidget);
    expect(find.text('×0'), findsOneWidget);
    expect(find.text('Tout va bien'), findsOneWidget);

    await tapKey(tester, NestsKeys.chickAdd);
    await _enter(tester, NestsKeys.chickRingNumber, 'frp-0100');
    await _enter(tester, NestsKeys.chickWeightG, '250');
    await _choose(tester, NestsKeys.chickSex, 'female_probable');
    await _enter(tester, NestsKeys.chickWingMm, '98');
    expect(find.text('14 jours · née le 01/06/2026'), findsOneWidget);
    await tapKey(tester, NestsKeys.chickSave);
    await reveal(tester, NestsKeys.chick(0));
    expect(qa(NestsKeys.chick(0)), findsOneWidget);
    expect(find.textContaining('FRP-0100'), findsOneWidget);
    expect(find.textContaining('14 jours · née le 01/06/2026'), findsOneWidget);

    await _clearToast(tester);
    await tapKey(tester, NestsKeys.detailEdit);
    await _enter(tester, NestsKeys.formChicksMax, '3');
    await _enter(tester, NestsKeys.formFledgedBeforeHarvest, '2');
    await _enter(tester, NestsKeys.formFledgedAfterHarvest, '1');
    expect(find.text("Total à l'envol\u202f: 3"), findsOneWidget);
    await reveal(tester, NestsKeys.formHarvestOn);
    await tester.tap(qa(NestsKeys.formHarvestOn));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await _choose(tester, NestsKeys.formHarvestPrecision, 'before');
    await _enter(tester, NestsKeys.formEggsCount, '12');
    await reveal(tester, NestsKeys.formWarning);
    expect(qa(NestsKeys.formWarning), findsOneWidget);
    expect(find.textContaining('Valeur inhabituelle'), findsOneWidget);
    expect(find.textContaining('1 valeur inhabituelle'), findsOneWidget);
    await _enter(tester, NestsKeys.formEggsCount, '4');
    await reveal(tester, NestsKeys.formSave);
    expect(qa(NestsKeys.formWarning), findsNothing);
    await tapKey(tester, NestsKeys.formSave);

    await tapKey(tester, NestsKeys.transition('fledged'));
    await tapKey(tester, NestsKeys.transitionConfirm);
    await tapKey(tester, NestsKeys.transition('fledged_cleared'));
    await tapKey(tester, NestsKeys.transitionConfirm);
    await _expectAction(tester, 'Fiche prête à exporter');
    expect(find.textContaining('Changer le statut'), findsNothing);

    await tapKey(tester, NestsKeys.history);
    expect(qa(NestsKeys.historyEvent(5)), findsOneWidget);
    expect(qa(NestsKeys.historyEvent(6)), findsNothing);
    Navigator.of(tester.element(find.byType(SbSheetFrame))).pop();
    await settle(tester);
    await tester.pump(const Duration(seconds: 8));
    await settle(tester);
    expect(find.byType(SnackBar), findsNothing);

    await tapKey(tester, NestsKeys.detailDelete);
    await tapKey(tester, NestsKeys.detailDeleteConfirm);
    expect(qa(NestsKeys.empty), findsOneWidget);
    final rows = await db.nestsDao.nestById(
      (await db.select(db.nests).get()).single.id,
    );
    expect(rows!.deletedAt, isNotNull);
    expect(rows.fledgedTotal, 3);
    expect(rows.protectionMovesTotalM, 35);
    expect(rows.nationalCode, isNull);
    await disposeApp(tester);
  });

  testWidgets('failed transition stores the cause typed in the dialog',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _offline));
    await settle(tester);
    await tapKey(tester, 'shell.nav.nests');
    await tapKey(tester, NestsKeys.create);
    await tapKey(tester, NestsKeys.formSave);
    await tapKey(tester, NestsKeys.transition('located'));
    await tapKey(tester, NestsKeys.transitionConfirm);
    await tapKey(tester, NestsKeys.transition('failed'));
    await tester.enterText(qa(NestsKeys.transitionNote), 'Prédation');
    await tester.pump();
    await tapKey(tester, NestsKeys.transitionConfirm);
    final row = (await db.select(db.nests).get()).single;
    expect(row.status, 'failed');
    expect(row.failureCause, 'Prédation');
    await _expectAction(tester, 'Fiche prête à exporter');
    await disposeApp(tester);
  });

  testWidgets('community nest is read only and shows its exact position',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final json = nestJson('NEST_BRUNO', lat: 48.7, lon: 6.2);
    await tester.pumpWidget(
      appWith(db, (o) async {
        if (o.path == '/nests/NEST_BRUNO') {
          return (
            status: 200,
            body: {...json, 'status_history': [], 'visits': [], 'chicks': [], 'photos': []},
          );
        }
        return (status: 503, body: {'code': 'internal', 'status': 503});
      }),
    );
    await settle(tester);
    final context = tester.element(qa('shell.nav.nests'));
    GoRouter.of(context).push('/nests/NEST_BRUNO');
    await settle(tester);
    expect(qa(NestsKeys.detailPrecision), findsOneWidget);
    expect(find.text('Position exacte'), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(qa(NestsKeys.detailEdit), findsNothing);
    expect(qa(NestsKeys.transition('failed')), findsNothing);
    expect(qa(NestsKeys.detailFarmerContact), findsNothing);
    await disposeApp(tester);
  });
}
