import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/nest_jump_bar.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';

Future<({int status, Object? body})> _offline(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

Future<void> _reveal(WidgetTester tester, String key) async {
  if (qa(key).evaluate().isEmpty) {
    await tester.scrollUntilVisible(
      qa(key),
      300,
      scrollable: find
          .descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable))
          .first,
    );
  }
  await tester.ensureVisible(qa(key));
  await tester.pump();
}

Future<void> _enter(WidgetTester tester, String key, String text) async {
  await _reveal(tester, key);
  await tester.enterText(qa(key), text);
  await tester.pump();
}

bool _saveEnabled(WidgetTester tester) => tester
        .widget<SbButton>(
          find.ancestor(of: qa(NestsKeys.formSave), matching: find.byType(SbButton)),
        )
        .onPressed !=
    null;

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<void> open(WidgetTester tester, String location) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await FeatureApp(db, _offline).open(tester, location);
  }

  testWidgets('jump chips exist for every section and scroll to it', (tester) async {
    await open(tester, '/nests/new');
    expect(qa(NestsKeys.formScreen), findsOneWidget);
    for (final s in nestFormSections) {
      expect(qa(NestsKeys.formJump(s)), findsOneWidget, reason: s);
    }
    expect(find.byType(AppBar), findsNothing);

    final method = find.byKey(
      const ValueKey(NestsKeys.formProtectionMethod),
      skipOffstage: false,
    );
    expect(tester.getTopLeft(method).dy, greaterThan(892));
    await tester.ensureVisible(qa(NestsKeys.formJump('protection')));
    await tester.tap(qa(NestsKeys.formJump('protection')));
    await settle(tester);
    expect(tester.getTopLeft(method).dy, lessThan(450));

    await tester.ensureVisible(qa(NestsKeys.formJump('farmer')));
    await tester.tap(qa(NestsKeys.formJump('farmer')));
    await settle(tester);
    expect(tester.getTopLeft(qa(NestsKeys.formFarmerContact)).dy, lessThan(892));
    await disposeApp(tester);
  });

  testWidgets('save is disabled while the form is invalid', (tester) async {
    await open(tester, '/nests/new');
    expect(_saveEnabled(tester), isTrue);
    expect(qa(NestsKeys.formValidationError), findsNothing);
    await _enter(tester, NestsKeys.formSeasonYear, '12');
    expect(_saveEnabled(tester), isFalse);
    expect(qa(NestsKeys.formValidationError), findsOneWidget);
    expect(find.textContaining('Saison entre 1990 et 2100'), findsWidgets);
    await _enter(tester, NestsKeys.formSeasonYear, '2026');
    expect(_saveEnabled(tester), isTrue);
    await disposeApp(tester);
  });

  testWidgets('unusual values show a non blocking warning', (tester) async {
    await open(tester, '/nests/new');
    expect(qa(NestsKeys.formWarning), findsNothing);
    await _enter(tester, NestsKeys.formEggsCount, '12');
    expect(qa(NestsKeys.formWarning), findsOneWidget);
    expect(find.textContaining('Valeur inhabituelle'), findsNWidgets(2));
    expect(qa('${NestsKeys.formEggsCount}.warning'), findsOneWidget);
    expect(_saveEnabled(tester), isTrue);
    await _enter(tester, NestsKeys.formEggsCount, '4');
    expect(qa(NestsKeys.formWarning), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('numeric text fields keep digits only and blank counts stay blank', (tester) async {
    await open(tester, '/nests/new');
    await _enter(tester, NestsKeys.formSeasonYear, '20a2 6');
    final field = tester.widget<EditableText>(
      find.descendant(of: qa(NestsKeys.formSeasonYear), matching: find.byType(EditableText)),
    );
    expect(field.controller.text, '2026');
    await _reveal(tester, NestsKeys.formEggsCount);
    final eggs = tester.widget<EditableText>(
      find.descendant(of: qa(NestsKeys.formEggsCount), matching: find.byType(EditableText)),
    );
    expect(eggs.controller.text, isEmpty);
    await disposeApp(tester);
  });

  testWidgets('empty dates read "Non renseignée" and can be cleared', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, NestsKeys.formNestFoundOn);
    final unset = t.nests.form_ui.date_unset;
    expect(
      find.descendant(of: qa(NestsKeys.formNestFoundOn), matching: find.text(unset)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: qa(NestsKeys.formNestFoundOn),
        matching: find.byIcon(Icons.close_rounded),
      ),
      findsNothing,
    );
    await tester.tap(qa(NestsKeys.formNestFoundOn));
    await settle(tester);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(
      find.descendant(of: qa(NestsKeys.formNestFoundOn), matching: find.text(unset)),
      findsNothing,
    );
    final clear = find.descendant(
      of: qa(NestsKeys.formNestFoundOn),
      matching: find.byIcon(Icons.close_rounded),
    );
    expect(clear, findsOneWidget);
    await tester.tap(clear);
    await settle(tester);
    expect(
      find.descendant(of: qa(NestsKeys.formNestFoundOn), matching: find.text(unset)),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('long lists open a searchable sheet, short lists are segments',
      (tester) async {
    await open(tester, '/nests/new');
    expect(qa('${NestsKeys.formSpecies}.option.pygargus'), findsOneWidget);
    expect(qa('${NestsKeys.formSheetType}.option.CPL'), findsOneWidget);
    await _reveal(tester, NestsKeys.formHabitat);
    await tester.tap(qa(NestsKeys.formHabitat));
    await settle(tester);
    expect(find.text(t.nests.form_ui.search), findsOneWidget);
    await tester.enterText(find.byType(EditableText).last, 'blé');
    await tester.pump();
    expect(qa('${NestsKeys.formHabitat}.option.BLE'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('farmer contact is explained as private', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, NestsKeys.formFarmerContact);
    expect(find.text(t.nests.form_ui.farmer_privacy), findsOneWidget);
    await disposeApp(tester);
  });
}
