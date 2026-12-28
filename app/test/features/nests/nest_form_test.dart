import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/nests/nest_jump_bar.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/features/nests/place_autofill.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sauvbusard/features/nests/nest_draft.dart';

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

  Future<FeatureApp> open(
    WidgetTester tester,
    String location, {
    List<Override> extra = const [],
  }) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = FeatureApp(db, _offline, extra: extra);
    await app.open(tester, location);
    return app;
  }

  String textOf(WidgetTester tester, String key) => tester
      .widget<EditableText>(
        find.descendant(
          of: find.byKey(ValueKey<String>(key), skipOffstage: false),
          matching: find.byType(EditableText),
          skipOffstage: false,
        ),
      )
      .controller
      .text;

  Future<String> shown(WidgetTester tester, String key) async {
    await _reveal(tester, key);
    return textOf(tester, key);
  }

  String? communeDetail() {
    final f = find.descendant(of: qa(NestsKeys.formCommuneDetail), matching: find.byType(Text));
    return f.evaluate().isEmpty ? null : (f.evaluate().first.widget as Text).data;
  }

  Finder communeShows(String label) =>
      find.descendant(of: qa(NestsKeys.formCommune), matching: find.text(label));

  Future<void> pickCommune(WidgetTester tester, String query, String insee) async {
    await _reveal(tester, NestsKeys.formCommune);
    await tester.tap(qa(NestsKeys.formCommune));
    await settle(tester);
    await tester.enterText(qa(NestsKeys.formCommuneSearch), query);
    await tester.pump();
    await tester.tap(qa(NestsKeys.formCommuneOption(insee)));
    await settle(tester);
  }

  Future<void> moveGps(
    WidgetTester tester,
    FeatureApp app,
    double lat,
    double lon, {
    bool confirm = false,
  }) async {
    (app.container(tester).read(locationServiceProvider) as FakeLocationService)
        .setPosition(GeoFix(lat: lat, lon: lon, accuracyM: 5));
    await _reveal(tester, NestsKeys.formLocationGps);
    await tester.tap(qa(NestsKeys.formLocationGps));
    await settle(tester);
    if (confirm) {
      await tester.tap(qa(NestsKeys.formGpsReplaceConfirm));
      await settle(tester);
    }
  }

  testWidgets('the position fills commune, lieu-dit and a local code', (tester) async {
    await open(tester, '/nests/new');
    await _reveal(tester, NestsKeys.formCommuneAuto);
    expect(communeShows('Toul (54200)'), findsOneWidget);
    expect(communeDetail(), 'Meurthe-et-Moselle · Grand Est · INSEE 54528');
    expect(qa(NestsKeys.formCommuneInsee), findsNothing);
    expect(qa(NestsKeys.formPlaceOutOfArea), findsNothing);
    final lieuDit = testGazetteer.lookup(48.68, 5.89)!.lieuDit!;
    expect(await shown(tester, NestsKeys.formLieuDit), lieuDit.name);
    expect(find.textContaining('Lieu-dit le plus proche, à'), findsOneWidget);
    await _reveal(tester, NestsKeys.formLocalCode);
    expect(await shown(tester, NestsKeys.formLocalCode), matches(RegExp(r'^Toul-\d\d-1$')));
    await disposeApp(tester);
  });

  testWidgets('a user edit survives a new position until the explicit fill', (tester) async {
    final app = await open(tester, '/nests/new');
    await _enter(tester, NestsKeys.formLieuDit, 'Mon champ');
    await _enter(tester, NestsKeys.formLocalCode, 'A-01');
    await moveGps(tester, app, 48.735, 5.82);
    expect(communeDetail(), endsWith('INSEE 54288'));
    expect(await shown(tester, NestsKeys.formLieuDit), 'Mon champ');
    expect(await shown(tester, NestsKeys.formLocalCode), 'A-01');
    await _reveal(tester, NestsKeys.formPlaceFill);
    await tester.tap(qa(NestsKeys.formPlaceFill));
    await settle(tester);
    expect(await shown(tester, NestsKeys.formLieuDit), 'les Plantes');
    expect(await shown(tester, NestsKeys.formLocalCode), 'A-01');
    expect(qa(NestsKeys.formPlaceFill), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('outside the area fields stay manual and the online search runs only on tap', (tester) async {
    final calls = <Uri>[];
    final app = await open(
      tester,
      '/nests/new',
      extra: [
        onlinePlaceLookupProvider.overrideWithValue(
          OnlinePlaceLookup((uri) async {
            calls.add(uri);
            if (uri.host == 'geo.api.gouv.fr') {
              return [
                {'nom': 'Commune fictive', 'code': '75056', 'codesPostaux': ['75001'], 'departement': {'code': '75', 'nom': 'Paris'}, 'region': {'code': '11', 'nom': 'Île-de-France'}},
              ];
            }
            return {'features': <Object?>[]};
          }),
        ),
      ],
    );
    await moveGps(tester, app, 48.85661, 2.35222);
    await _reveal(tester, NestsKeys.formPlaceOutOfArea);
    expect(communeDetail(), isNull);
    expect(await shown(tester, NestsKeys.formLocalCode), isEmpty);
    expect(calls, isEmpty);
    await _reveal(tester, NestsKeys.formPlaceOnline);
    await tester.tap(qa(NestsKeys.formPlaceOnline));
    await settle(tester);
    expect(calls.map((u) => '${u.queryParameters['lat']},${u.queryParameters['lon']}').toSet(), {'48.857,2.352'});
    expect(communeDetail(), 'Paris · Île-de-France · INSEE 75056');
    expect(communeShows('Commune fictive (75001)'), findsOneWidget);
    expect(qa(NestsKeys.formPlaceOutOfArea), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('a failed online search says so', (tester) async {
    final app = await open(
      tester,
      '/nests/new',
      extra: [
        onlinePlaceLookupProvider.overrideWithValue(
          OnlinePlaceLookup((uri) => throw StateError('network: $uri')),
        ),
      ],
    );
    await moveGps(tester, app, 48.85661, 2.35222);
    await _reveal(tester, NestsKeys.formPlaceOnline);
    await tester.tap(qa(NestsKeys.formPlaceOnline));
    await settle(tester);
    await _reveal(tester, NestsKeys.formPlaceOnlineError);
    expect(find.text(t.places.online_error), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('editing an existing nest keeps its values when it opens', (tester) async {
    final draft = NestDraft.blank('n1', 2026)
      ..lat = 48.68
      ..lon = 5.89
      ..communeInsee = '54395'
      ..lieuDit = 'Lieu fictif';
    final now = DateTime.utc(2026, 6, 15);
    await db.nestsDao.saveNest(draft.toCompanion(now: now, createdAt: now), now: now);
    final app = await open(tester, '/nests/n1/edit');
    expect(await shown(tester, NestsKeys.formLieuDit), 'Lieu fictif');
    await _reveal(tester, NestsKeys.formLocalCode);
    expect(await shown(tester, NestsKeys.formLocalCode), isEmpty);
    await _reveal(tester, NestsKeys.formCommune);
    expect(communeShows('Nancy (54000)'), findsOneWidget);
    expect(communeDetail(), endsWith('INSEE 54395'));
    expect(qa(NestsKeys.formCommuneAuto), findsNothing);
    expect(qa(NestsKeys.formPlaceFill), findsOneWidget);
    await moveGps(tester, app, 48.735, 5.82, confirm: true);
    expect(communeDetail(), endsWith('INSEE 54395'));
    expect(await shown(tester, NestsKeys.formLocalCode), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('the commune is corrected by name or postcode, never by typing the INSEE code', (tester) async {
    final app = await open(tester, '/nests/new');
    await _reveal(tester, NestsKeys.formCommune);
    await tester.tap(qa(NestsKeys.formCommune));
    await settle(tester);
    await tester.enterText(qa(NestsKeys.formCommuneSearch), 'autrey');
    await tester.pump();
    for (final (insee, dep) in [('54032', 'Meurthe-et-Moselle'), ('88021', 'Vosges')]) {
      expect(find.descendant(of: qa(NestsKeys.formCommuneOption(insee)), matching: find.text(dep)), findsOneWidget);
    }
    await tester.enterText(qa(NestsKeys.formCommuneSearch), 'EPIN');
    await tester.pump();
    expect(find.descendant(of: qa(NestsKeys.formCommuneOption('88160')), matching: find.text('Épinal (88000)')), findsOneWidget);
    await tester.tap(qa(NestsKeys.formCommuneOption('88160')));
    await settle(tester);
    expect(communeShows('Épinal (88000)'), findsOneWidget);
    expect(communeDetail(), 'Vosges · Grand Est · INSEE 88160');
    expect(qa(NestsKeys.formCommuneAuto), findsNothing);
    await moveGps(tester, app, 48.735, 5.82);
    expect(communeDetail(), endsWith('INSEE 88160'));
    await pickCommune(tester, '54200', '54528');
    expect(communeShows('Toul (54200)'), findsOneWidget);
    expect(qa(NestsKeys.formCommuneAuto), findsNothing);
    await moveGps(tester, app, 48.68, 5.89);
    expect(communeDetail(), endsWith('INSEE 54528'));
    expect(qa(NestsKeys.formCommuneAuto), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('an unknown commune can still be entered by INSEE code behind a disclosure', (tester) async {
    final app = await open(tester, '/nests/new');
    await moveGps(tester, app, 48.85661, 2.35222);
    expect(qa(NestsKeys.formCommuneInsee), findsNothing);
    await _reveal(tester, NestsKeys.formCommuneManual);
    await tester.tap(qa(NestsKeys.formCommuneManual));
    await settle(tester);
    await _enter(tester, NestsKeys.formCommuneInsee, '75056');
    expect(communeShows('Commune 75056'), findsOneWidget);
    expect(communeDetail(), 'INSEE 75056');
    await _enter(tester, NestsKeys.formCommuneInsee, '7505');
    expect(find.text(t.nests.validation.commune), findsWidgets);
    await disposeApp(tester);
  });

  testWidgets('jump chips exist for every section and scroll to it', (tester) async {
    await open(tester, '/nests/new');
    expect(qa(NestsKeys.formScreen), findsOneWidget);
    for (final s in nestFormSections) {
      expect(qa(NestsKeys.formJump(s)), findsOneWidget, reason: s);
    }
    expect(find.byType(AppBar), findsNothing);

    final method = find.byKey(
      const ValueKey(NestsKeys.formStakes),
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
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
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
    expect(find.textContaining('Valeur inhabituelle'), findsOneWidget);
    expect(find.text(t.nests.form.warning_one), findsOneWidget);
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
    await _reveal(tester, NestsKeys.formPairFoundOn);
    final unset = t.nests.form_ui.date_unset;
    expect(
      find.descendant(of: qa(NestsKeys.formPairFoundOn), matching: find.text(unset)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: qa(NestsKeys.formPairFoundOn),
        matching: find.byIcon(Icons.close_rounded),
      ),
      findsNothing,
    );
    await tester.tap(qa(NestsKeys.formPairFoundOn));
    await settle(tester);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(
      find.descendant(of: qa(NestsKeys.formPairFoundOn), matching: find.text(unset)),
      findsNothing,
    );
    final clear = find.descendant(
      of: qa(NestsKeys.formPairFoundOn),
      matching: find.byIcon(Icons.close_rounded),
    );
    expect(clear, findsOneWidget);
    await tester.tap(clear);
    await settle(tester);
    expect(
      find.descendant(of: qa(NestsKeys.formPairFoundOn), matching: find.text(unset)),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('long lists open a searchable sheet, short lists are segments',
      (tester) async {
    await open(tester, '/nests/new');
    expect(qa('${NestsKeys.formSpecies}.option.pygargus'), findsOneWidget);
    await _reveal(tester, '${NestsKeys.formSheetType}.option.CPL');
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
