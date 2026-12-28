import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/reference/codes.dart' as codes;
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/glossary/glossary_data.dart';
import 'package:sauvbusard/features/glossary/glossary_keys.dart';
import 'package:sauvbusard/features/glossary/glossary_screen.dart';
import 'package:sauvbusard/features/nests/nest_form_screen.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/features/settings/settings_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import '../nests/forms_golden_support.dart';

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

List<String> _texts(WidgetTester tester, Finder within) => [
      for (final w in tester.widgetList<Text>(
        find.descendant(of: within, matching: find.byType(Text)),
      ))
        w.data ?? w.textSpan?.toPlainText() ?? '',
    ];

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, String location) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await FeatureApp(db, _offline).open(tester, location);
  }

  testWidgets('the form shows plain labels with the national code as a caption', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, '${NestsKeys.formSheetType}.option.CPL');
    final cpl = qa('${NestsKeys.formSheetType}.option.CPL');
    final texts = _texts(tester, cpl);
    expect(texts.first, 'Couple cantonné (sans œufs ni poussins)');
    expect(texts, contains('CPL'));
    expect(texts.first, isNot('CPL'));
    final nid = _texts(tester, qa('${NestsKeys.formSheetType}.option.NID'));
    expect(nid.first, 'Nid avec œufs ou poussins');
    for (final code in ['birth', 'host', 'care_center', 'hack', 'release_site']) {
      await _reveal(tester, '${NestsKeys.formNestType}.option.$code');
    }
    final hack = _texts(tester, qa('${NestsKeys.formNestType}.option.hack'));
    expect(hack, ['Élevage au taquet', 'Taquet']);
    final care = _texts(tester, qa('${NestsKeys.formNestType}.option.care_center'));
    expect(care, ['Centre de soins', 'CDS']);
    final release = _texts(tester, qa('${NestsKeys.formNestType}.option.release_site'));
    expect(release, ['Site de lâcher']);
    expect(find.text('Culture d\'accueil'), findsNothing);
    expect(find.text('Type de culture', skipOffstage: false), findsOneWidget);
    await disposeApp(tester);
  });

  test('every option has a plain label that is not its code', () {
    for (final list in glossaryLists) {
      for (final code in list.codes) {
        final label = list.label(code);
        expect(label.toLowerCase(), isNot(code.toLowerCase()), reason: '${list.id}.$code');
        expect(label.length, greaterThan(3), reason: '${list.id}.$code');
        expect(label, isNot(matches(RegExp(r'^[A-Z]{2,5}$'))), reason: '${list.id}.$code');
      }
    }
  });

  testWidgets('the help button opens the field help and the glossary', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, '${NestsKeys.formNestType}.help');
    await tester.tap(qa('${NestsKeys.formNestType}.help'));
    await settle(tester);
    expect(qa(GlossaryKeys.helpSheet), findsOneWidget);
    expect(
      find.descendant(
        of: qa(GlossaryKeys.helpSheet),
        matching: find.textContaining('D\'où viennent les poussins suivis', findRichText: true),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: qa(GlossaryKeys.helpSheet), matching: find.textContaining('Élevage au taquet', findRichText: true)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: qa(GlossaryKeys.helpSheet), matching: find.textContaining('Taquet', findRichText: true)),
      findsOneWidget,
    );
    await tester.ensureVisible(qa(GlossaryKeys.helpGlossary));
    await tester.tap(qa(GlossaryKeys.helpGlossary));
    await settle(tester);
    expect(qa(GlossaryKeys.screen), findsOneWidget);
    expect(qa(GlossaryKeys.helpSheet), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('every helped field exposes a help button', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, '${NestsKeys.formMaleIdentity}.option.tagged_read');
    await tester.tap(qa('${NestsKeys.formMaleIdentity}.option.tagged_read'));
    await settle(tester);
    for (final key in [
      NestsKeys.formStatus,
      NestsKeys.formSheetType,
      NestsKeys.formNestType,
      NestsKeys.formLocalCode,
      NestsKeys.formHabitat,
      NestsKeys.formBroodStage,
      NestsKeys.formLayingCode,
      NestsKeys.formChicksRinged,
      NestsKeys.formProtectionMethod,
      NestsKeys.formStakes,
      NestsKeys.formMovesGroup,
      NestsKeys.formMaleIdentity,
      NestsKeys.formMaleTagCode,
      NestsKeys.formMaleMelanistic,
    ]) {
      await _reveal(tester, '$key.help');
      expect(qa('$key.help'), findsOneWidget, reason: key);
    }
    await disposeApp(tester);
  });

  testWidgets('no bare code is a label anywhere in the nest form', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, NestsKeys.formRemarks);
    final texts = [
      for (final w in tester.widgetList<Text>(find.byType(Text, skipOffstage: false)))
        (w.data ?? w.textSpan?.toPlainText() ?? '').trim(),
    ];
    final bare = {
      ...codes.sheetTypes,
      ...codes.habitats,
      ...codes.protectionMethods,
      ...codes.layingCodes,
    }..removeAll({'CPL', 'CDS'});
    for (final code in bare) {
      expect(texts, isNot(contains(code)), reason: code);
    }
    expect(texts.where((t) => t == 'CPL').length, 1);
    await tester.scrollUntilVisible(
      qa('${NestsKeys.formLayingCode}.option.OBS'),
      -300,
      scrollable: find
          .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
          .first,
    );
    expect(_texts(tester, qa('${NestsKeys.formLayingCode}.option.OBS')), ['Œufs vus et comptés']);
    expect(
      _texts(tester, qa('${NestsKeys.formLayingCode}.option.DED')),
      ['Nombre déduit (d\'après les poussins, les coquilles…)'],
    );
    await disposeApp(tester);
  });

  testWidgets('every field of the fixture shown in the form has its help inline', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, NestsKeys.formDroneUsed);
    await tester.tap(qa(NestsKeys.formDroneUsed));
    await settle(tester);
    await _reveal(tester, NestsKeys.formHarvestOn);
    await tester.tap(qa(NestsKeys.formHarvestOn));
    await settle(tester);
    await tester.tap(find.text('OK'));
    await settle(tester);
    await _reveal(tester, '${NestsKeys.formMaleIdentity}.option.tagged_read');
    await tester.tap(qa('${NestsKeys.formMaleIdentity}.option.tagged_read'));
    await settle(tester);
    for (final id in [
      'sheet_type',
      'nest_type',
      'habitat',
      'local_code',
      'status',
      'harvest_precision',
      'brood_stage',
      'laying_code',
      'protection_method',
      'stakes',
      'moves',
      'adult_identity',
      'tag_code',
      'melanistic',
      'chicks_ringed',
      'drone_used',
      'drone_flights',
      'harvest_on',
      'eggs_unhatched',
      'fledged_before_harvest',
      'fledged_after_harvest',
      'fledged_ringed',
      'failure_cause',
      'protection_installed_on',
      'protection_removed_on',
    ]) {
      final help = find.text(glossaryFieldHelp(id), skipOffstage: false);
      if (help.evaluate().isEmpty) {
        final position = tester
            .state<ScrollableState>(
              find
                  .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
                  .first,
            )
            .position;
        position.jumpTo(0);
        await tester.pump();
        for (var i = 0; i < 80 && help.evaluate().isEmpty; i++) {
          position.jumpTo(position.pixels + 400);
          await tester.pump();
        }
      }
      expect(help, findsWidgets, reason: id);
    }
    await disposeApp(tester);
  });

  testWidgets('the behaviour sheet shows each meaning, grouped, without the help', (tester) async {
    await open(tester, '/capture');
    await _reveal(tester, CaptureKeys.behaviour);
    expect(_texts(tester, qa(CaptureKeys.behaviour)).first, 'Vu en période de nidification · indice 1');
    await tester.tap(qa(CaptureKeys.behaviour));
    await settle(tester);
    await tester.ensureVisible(qa('${CaptureKeys.behaviour}.option.4'));
    for (final group in ['Hors nidification', 'Nidification possible', 'Nidification probable', 'Nidification certaine']) {
      expect(find.textContaining(group, skipOffstage: false), findsWidgets, reason: group);
    }
    final five = _texts(tester, qa('${CaptureKeys.behaviour}.option.5'));
    expect(five.first, 'Passage de proie');
    expect(five.last, '5');
    expect(five, ['Passage de proie', '5']);
    expect(_texts(tester, qa('${CaptureKeys.behaviour}.option.none')).first, 'Hors période de nidification');
    await tester.tap(qa('${CaptureKeys.behaviour}.option.4'));
    await settle(tester);
    expect(qa(CaptureKeys.behaviourSheet), findsNothing);
    expect(_texts(tester, qa(CaptureKeys.behaviour)).first, 'Construction du nid · indice 4');
    await disposeApp(tester);
  });

  testWidgets('the glossary opens from the settings and its search filters', (tester) async {
    await open(tester, '/settings');
    await _reveal(tester, SettingsKeys.glossary);
    await tester.tap(qa(SettingsKeys.glossary));
    await settle(tester);
    expect(qa(GlossaryKeys.screen), findsOneWidget);
    expect(qa(GlossaryKeys.entry('sheet_type')), findsOneWidget);
    await tester.enterText(qa(GlossaryKeys.search), 'couple cantonne');
    await settle(tester);
    expect(qa(GlossaryKeys.entry('sheet_type.CPL')), findsOneWidget);
    expect(qa(GlossaryKeys.entry('cantonne')), findsOneWidget);
    await tester.enterText(qa(GlossaryKeys.search), 'TAQUET');
    await settle(tester);
    expect(qa(GlossaryKeys.entry('nest_type.hack')), findsOneWidget);
    expect(qa(GlossaryKeys.entry('sheet_type.CPL')), findsNothing);
    expect(
      find.descendant(
        of: qa(GlossaryKeys.entry('nest_type.hack')),
        matching: find.textContaining('Élevage au taquet', findRichText: true),
      ),
      findsOneWidget,
    );
    await tester.enterText(qa(GlossaryKeys.search), 'comptes sur place');
    await settle(tester);
    expect(qa(GlossaryKeys.entry('laying_code.OBS')), findsOneWidget);
    await tester.enterText(qa(GlossaryKeys.search), 'zzzzqq');
    await settle(tester);
    expect(qa(GlossaryKeys.empty), findsOneWidget);
    await disposeApp(tester);
  });

  for (final mode in SbMode.values) {
    testWidgets('360 px at 200 percent without overflow (${mode.name})', (tester) async {
      final db = memoryDatabase();
      addTearDown(db.close);
      for (final screen in <Widget>[const NestFormScreen(), const GlossaryScreen()]) {
        final key = GlobalKey();
        await pumpScreen(
          tester,
          db,
          screen,
          mode: mode,
          scale: 2,
          boundary: key,
          width: 360,
          height: 740,
        );
        expect(tester.takeException(), isNull);
        if (screen is NestFormScreen) {
          await _reveal(tester, '${NestsKeys.formNestType}.help');
          await tester.tap(qa('${NestsKeys.formNestType}.help'));
          await settle(tester);
          expect(tester.takeException(), isNull);
          expect(qa(GlossaryKeys.helpSheet), findsOneWidget);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
      }
    });
  }
}
