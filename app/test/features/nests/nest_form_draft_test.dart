import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/ui.dart' show sbDefaultBadgeKey;
import 'package:sauvbusard/features/nests/nest_draft.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

Future<void> _reveal(WidgetTester tester, String key) async {
  if (qa(key).evaluate().isEmpty) {
    final scrollable = find
        .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
        .first;
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(qa(key), 300, scrollable: scrollable);
  }
  await tester.ensureVisible(qa(key));
  await tester.pump();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await _reveal(tester, key);
  await tester.enterText(qa(key), text);
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await _reveal(tester, key);
  await tester.tap(qa(key));
  await settle(tester);
}

Future<void> _blur(WidgetTester tester) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
}

String _textOfNow(WidgetTester tester, String key) => tester
    .widget<EditableText>(
      find.descendant(
          of: find.byKey(ValueKey<String>(key), skipOffstage: false),
          matching: find.byType(EditableText),
          skipOffstage: false,
        ),
    )
    .controller
    .text;

Future<String> _shown(WidgetTester tester, String key) async {
  await _reveal(tester, key);
  return _textOfNow(tester, key);
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<FeatureApp> open(WidgetTester tester, String location) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = FeatureApp(db, _offline);
    await app.open(tester, location);
    return app;
  }

  Future<void> goTo(WidgetTester tester, FeatureApp app, String location) async {
    app.container(tester).read(routerProvider).go(location);
    await settle(tester);
  }

  Future<void> saveNest() async {
    final draft = NestDraft.blank('n1', 2026)
      ..lat = 48.68
      ..lon = 5.89
      ..communeInsee = '54528';
    final now = DateTime.utc(2026, 6, 15);
    await db.nestsDao.saveNest(draft.toCompanion(now: now, createdAt: now), now: now);
  }

  group('draft', () {
    testWidgets('closing keeps the touched form and Abandonner drops it', (tester) async {
      final app = await open(tester, '/nests/new');
      expect(qa(NestsKeys.draftNotice), findsNothing);
      await _enter(tester, NestsKeys.formLieuDit, 'Mon champ');
      await tester.tap(qa('shell.close'));
      await settle(tester);
      expect(qa(NestsKeys.formScreen), findsNothing);

      await goTo(tester, app, '/nests/new');
      expect(qa(NestsKeys.draftNotice), findsOneWidget);
      expect(find.text(t.nests.draft.resumed_nest), findsOneWidget);
      expect(await _shown(tester, NestsKeys.formLieuDit), 'Mon champ');

      await _tap(tester, NestsKeys.draftDiscard);
      expect(find.text(t.nests.draft.discard_nest_title), findsOneWidget);
      await tester.tap(qa(NestsKeys.draftKeep));
      await settle(tester);
      expect(qa(NestsKeys.draftNotice), findsOneWidget);
      expect(await _shown(tester, NestsKeys.formLieuDit), 'Mon champ');

      await _tap(tester, NestsKeys.draftDiscard);
      await tester.tap(qa(NestsKeys.draftDiscardConfirm));
      await settle(tester);
      expect(qa(NestsKeys.draftNotice), findsNothing);
      expect(await _shown(tester, NestsKeys.formLieuDit), isNot('Mon champ'));
      await disposeApp(tester);
    });

    testWidgets('an untouched form leaves no draft', (tester) async {
      final app = await open(tester, '/nests/new');
      await tester.tap(qa('shell.close'));
      await settle(tester);
      await goTo(tester, app, '/nests/new');
      expect(qa(NestsKeys.draftNotice), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('saving ends the draft', (tester) async {
      final app = await open(tester, '/nests/new');
      await _enter(tester, NestsKeys.formLieuDit, 'Mon champ');
      await _tap(tester, NestsKeys.formSave);
      expect(qa(NestsKeys.formScreen), findsNothing);
      await goTo(tester, app, '/nests/new');
      expect(qa(NestsKeys.draftNotice), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('editing asks before dropping changes', (tester) async {
      await saveNest();
      await open(tester, '/nests/n1/edit');
      await tester.tap(qa('shell.close'));
      await settle(tester);
      expect(qa(NestsKeys.formScreen), findsNothing);

      await open(tester, '/nests/n1/edit');
      await _enter(tester, NestsKeys.formRemarks, 'Changé');
      await tester.tap(qa('shell.close'));
      await settle(tester);
      expect(find.text(t.nests.draft.discard_edit_title), findsOneWidget);
      await tester.tap(qa(NestsKeys.draftKeep));
      await settle(tester);
      expect(qa(NestsKeys.formScreen), findsOneWidget);
      expect(await _shown(tester, NestsKeys.formRemarks), 'Changé');
      await tester.tap(qa('shell.close'));
      await settle(tester);
      await tester.tap(qa(NestsKeys.draftDiscardConfirm));
      await settle(tester);
      expect(qa(NestsKeys.formScreen), findsNothing);
      await disposeApp(tester);
    });
  });

  group('defaults', () {
    testWidgets('initial values read as defaults until touched', (tester) async {
      await open(tester, '/nests/new');
      final badges = find.byKey(sbDefaultBadgeKey, skipOffstage: false);
      expect(badges, findsNWidgets(7));
      await _tap(tester, '${NestsKeys.formSpecies}.option.pygargus');
      expect(badges, findsNWidgets(6));
      await _reveal(tester, NestsKeys.formProtectionMethod);
      expect(find.textContaining('(${t.capture.default_value})'), findsWidgets);
      await disposeApp(tester);
    });

    testWidgets('only the position is required and the form says so', (tester) async {
      await open(tester, '/nests/new');
      expect(find.text(t.nests.form.required_hint), findsOneWidget);
      expect(qa(NestsKeys.formValidationError), findsNothing);
      await disposeApp(tester);
    });

    test('the sheet type follows the status and the counts until chosen', () {
      final draft = NestDraft.blank('x', 2026);
      expect(draft.resolvedSheetType, 'CPL');
      draft.eggsCount = '3';
      expect(draft.resolvedSheetType, 'NID');
      draft.eggsCount = '';
      draft.status = 'located';
      expect(draft.resolvedSheetType, 'NID');
      draft
        ..choose('sheet_type')
        ..sheetType = 'CPL';
      expect(draft.resolvedSheetType, 'CPL');
    });

    testWidgets('the species offers the rarer birds behind « plus »', (tester) async {
      await open(tester, '/nests/new');
      expect(qa(NestsKeys.formSpeciesMore), findsOneWidget);
      expect(qa('${NestsKeys.formSpecies}.option.macrourus'), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('the status shows the entry statuses and hides the others', (tester) async {
      await open(tester, '/nests/new');
      await _reveal(tester, NestsKeys.formStatus);
      expect(qa('${NestsKeys.formStatus}.option.suspected'), findsOneWidget);
      expect(qa('${NestsKeys.formStatus}.option.located'), findsOneWidget);
      expect(qa('${NestsKeys.formStatus}.option.failed'), findsNothing);
      await disposeApp(tester);
    });
  });

  group('validation', () {
    testWidgets('the season is not flagged while typing and blank stays blank', (tester) async {
      await open(tester, '/nests/new');
      await _enter(tester, NestsKeys.formSeasonYear, '20');
      expect(qa(NestsKeys.formValidationError), findsNothing);
      expect(find.text(t.nests.validation.year), findsNothing);
      await _blur(tester);
      expect(qa(NestsKeys.formValidationError), findsOneWidget);
      expect(find.text(t.nests.validation.year), findsWidgets);
      await _enter(tester, NestsKeys.formSeasonYear, '');
      expect(await _shown(tester, NestsKeys.formSeasonYear), isEmpty);
      await _enter(tester, NestsKeys.formSeasonYear, '2026');
      await _blur(tester);
      expect(qa(NestsKeys.formValidationError), findsNothing);
      await disposeApp(tester);
    });

    testWidgets('tapping the reason scrolls to the field', (tester) async {
      await open(tester, '/nests/new');
      await _enter(tester, NestsKeys.formSeasonYear, '12');
      await _blur(tester);
      await tester.ensureVisible(qa(NestsKeys.formJump('remarks')));
      await tester.tap(qa(NestsKeys.formJump('remarks')));
      await settle(tester);
      final season = find.byKey(
        const ValueKey<String>(NestsKeys.formSeasonYear),
        skipOffstage: false,
      );
      expect(tester.getTopLeft(season).dy, lessThan(0));
      await tester.tap(qa(NestsKeys.formValidationError));
      await settle(tester);
      final top = tester.getTopLeft(season).dy;
      expect(top, greaterThan(0));
      expect(top, lessThan(450));
      await disposeApp(tester);
    });

    testWidgets('a too long wing tag names the bird', (tester) async {
      await open(tester, '/nests/new');
      await _tap(tester, '${NestsKeys.formFemaleIdentity}.option.tagged_read');
      await _enter(tester, NestsKeys.formFemaleTagCode, 'A' * 17);
      expect(find.textContaining('${t.nests.fields.female} · '), findsWidgets);
      await disposeApp(tester);
    });

    test('a date out of order names both dates and the later field', () {
      final draft = NestDraft.blank('x', 2026)
        ..nestFoundOn = '2026-06-10'
        ..firstVisitOn = '2026-06-01';
      final warnings = draft.fieldWarnings();
      final message = warnings[NestsKeys.formFirstVisitOn]!;
      expect(message, contains(t.nests.fields.first_visit_on));
      expect(message, contains(t.nests.fields.nest_found_on));
      expect(warnings.containsKey(NestsKeys.formNestFoundOn), isFalse);
    });

    testWidgets('the bar counts the unusual values and points to them', (tester) async {
      await open(tester, '/nests/new');
      await _enter(tester, NestsKeys.formEggsCount, '12');
      expect(find.text(t.nests.form.warning_one), findsOneWidget);
      expect(find.text(t.nests.form.warning_see), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('adults', () {
    testWidgets('code fields appear only when the identity needs them', (tester) async {
      await open(tester, '/nests/new');
      await _reveal(tester, NestsKeys.formMaleIdentity);
      expect(qa(NestsKeys.formMaleTagCode), findsNothing);
      expect(qa(NestsKeys.formMaleRing), findsNothing);
      await _tap(tester, '${NestsKeys.formMaleIdentity}.option.tagged_read');
      expect(qa(NestsKeys.formMaleTagCode), findsOneWidget);
      expect(qa(NestsKeys.formMaleRing), findsNothing);
      await _tap(tester, '${NestsKeys.formMaleIdentity}.option.ringed');
      expect(qa(NestsKeys.formMaleRing), findsOneWidget);
      await disposeApp(tester);
    });
  });

  group('place and position', () {
    testWidgets('a new season recomputes the proposed local code until one is typed', (tester) async {
      await open(tester, '/nests/new');
      await _reveal(tester, NestsKeys.formLocalCode);
      expect(await _shown(tester, NestsKeys.formLocalCode), matches(RegExp(r'^Toul-\d\d-1$')));
      await _enter(tester, NestsKeys.formSeasonYear, '2025');
      expect(await _shown(tester, NestsKeys.formLocalCode), 'Toul-25-1');
      await _enter(tester, NestsKeys.formLocalCode, 'A-01');
      await _enter(tester, NestsKeys.formSeasonYear, '2024');
      expect(await _shown(tester, NestsKeys.formLocalCode), 'A-01');
      await disposeApp(tester);
    });

    testWidgets('replacing the position of a nest asks with the distance, then offers undo', (tester) async {
      await saveNest();
      final app = await open(tester, '/nests/n1/edit');
      (app.container(tester).read(locationServiceProvider) as FakeLocationService)
          .setPosition(const GeoFix(lat: 48.735, lon: 5.82, accuracyM: 8));
      await _tap(tester, NestsKeys.formLocationGps);
      expect(find.text(t.nests.form.gps_replace_title), findsOneWidget);
      expect(find.textContaining('km'), findsWidgets);
      await tester.tap(qa(NestsKeys.formGpsReplaceKeep));
      await settle(tester);
      expect(find.textContaining('48.68000'), findsOneWidget);

      await _tap(tester, NestsKeys.formLocationGps);
      await tester.tap(qa(NestsKeys.formGpsReplaceConfirm));
      await settle(tester);
      expect(find.textContaining('48.73500'), findsOneWidget);
      expect(qa(NestsKeys.formGpsAccuracy), findsOneWidget);
      expect(find.textContaining('± 8 m'), findsOneWidget);
      await tester.tap(qa(NestsKeys.formToastUndo));
      await settle(tester);
      expect(find.textContaining('48.68000'), findsOneWidget);
      await disposeApp(tester);
    });

    testWidgets('removing a move names it and can be undone', (tester) async {
      await open(tester, '/nests/new');
      await _tap(tester, NestsKeys.formMoveAdd);
      await _enter(tester, NestsKeys.formMove(0), '15');
      await _tap(tester, NestsKeys.formMoveAdd);
      await _enter(tester, NestsKeys.formMove(1), '20');
      expect(
        find.bySemanticsLabel(t.nests.fields.move_remove_n(n: '2', value: '20 m')),
        findsOneWidget,
      );
      await _tap(tester, NestsKeys.formMoveRemove(0));
      expect(qa(NestsKeys.formMove(1)), findsNothing);
      expect(await _shown(tester, NestsKeys.formMove(0)), '20');
      await tester.tap(qa(NestsKeys.formToastUndo));
      await settle(tester);
      expect(await _shown(tester, NestsKeys.formMove(0)), '15');
      expect(await _shown(tester, NestsKeys.formMove(1)), '20');
      await disposeApp(tester);
    });
  });

  group('conditional fields', () {
    testWidgets('drone flights and date precision only appear when they apply', (tester) async {
      await open(tester, '/nests/new');
      await _reveal(tester, NestsKeys.formDroneUsed);
      expect(qa(NestsKeys.formDroneFlights), findsNothing);
      expect(qa(NestsKeys.formHarvestPrecision), findsNothing);
      await tester.tap(qa(NestsKeys.formDroneUsed));
      await settle(tester);
      expect(qa(NestsKeys.formDroneFlights), findsOneWidget);
      await _reveal(tester, NestsKeys.formHarvestOn);
      await tester.tap(qa(NestsKeys.formHarvestOn));
      await settle(tester);
      await tester.tap(find.text('OK'));
      await settle(tester);
      await _reveal(tester, '${NestsKeys.formHarvestPrecision}.help');
      expect(qa(NestsKeys.formHarvestPrecision), findsOneWidget);
      await disposeApp(tester);
    });
  });
}
