import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/nests/nest_draft.dart';
import 'package:sauvbusard/features/nests/place_autofill.dart';
import 'package:sauvbusard/features/nests/place_block.dart';
import 'package:sauvbusard/features/nests/places.dart';

import '../../support/test_app.dart';

Commune _commune(String insee, String name) => Commune(
      insee: insee,
      name: name,
      postcodes: const ['54200'],
      departementCode: '54',
      departementName: 'Meurthe-et-Moselle',
      regionCode: '44',
      regionName: 'Grand Est',
      core: true,
    );

final _toul = Place(_commune('54528', 'Toul'), const LieuDit('le Grand Pré', 120));
final _lagney = Place(_commune('54288', 'Lagney'), const LieuDit('les Plantes', 145));
String _code(String name) => '$name-26-1';

void main() {
  final g = testGazetteer;

  group('offline gazetteer', () {
    test('covers 54, 55, 88 and a margin of neighbouring communes', () {
      final core = g.communes.where((c) => c.core).toList();
      expect(core.map((c) => c.departementCode).toSet(), {'54', '55', '88'});
      expect(core.length, greaterThan(1500));
      expect(g.communes.any((c) => !c.core && c.departementCode == '57'), isTrue);
    });

    for (final f in [
      (48.6753, 5.8917, '54528', 'Toul', '54200', 'Meurthe-et-Moselle'),
      (48.7727, 5.1602, '55029', 'Bar-le-Duc', '55000', 'Meuse'),
      (48.1724, 6.4497, '88160', 'Épinal', '88000', 'Vosges'),
      (49.1598, 5.3844, '55545', 'Verdun', '55100', 'Meuse'),
      (48.6921, 6.1844, '54395', 'Nancy', '54000', 'Meurthe-et-Moselle'),
    ]) {
      test('places ${f.$1}, ${f.$2} in ${f.$4}', () {
        final c = g.lookup(f.$1, f.$2)!.commune;
        expect(c.insee, f.$3);
        expect(c.name, f.$4);
        expect(c.postcodes.first, f.$5);
        expect(c.departementName, f.$6);
        expect(c.regionName, 'Grand Est');
        expect(c.core, isTrue);
      });
    }

    test('fills a neighbouring commune of the margin', () {
      final c = g.lookup(49.0597, 5.9918)!.commune;
      expect((c.insee, c.name, c.departementName, c.core), ('57254', 'Gorze', 'Moselle', false));
      expect(c.postcodes, ['57680']);
    });

    for (final f in [
      (48.7, 5.95, '54232', 'le Grand Pré des Sauts'),
      (48.95, 5.55, '55274', 'les Longs Champs'),
      (48.735, 5.82, '54288', 'les Plantes'),
    ]) {
      test('suggests the nearest lieu-dit ${f.$4}', () {
        final p = g.lookup(f.$1, f.$2)!;
        expect(p.commune.insee, f.$3);
        expect(p.lieuDit!.name, f.$4);
        expect(p.lieuDit!.distanceM, lessThan(200));
      });
    }

    test('returns nothing outside the bundled area', () {
      expect(g.lookup(48.8566, 2.3522), isNull);
      expect(g.lookup(48.5734, 7.7521), isNull);
      expect(g.lookup(49.1193, 6.1757), isNull);
    });

    test('finds a commune by INSEE and formats labels', () {
      expect(g.byInsee(' 54528 ')!.label, 'Toul (54200)');
      expect(g.byInsee('75056'), isNull);
      expect(distanceLabel(96), '100 m');
      expect(distanceLabel(4), '10 m');
      expect(distanceLabel(1430), '1,4 km');
    });

    test('rejects an unknown file', () {
      expect(
        () => Gazetteer.decode(Uint8List.fromList([1, 2, 3, 4])),
        throwsFormatException,
      );
    });
  });

  group('commune search', () {
    test('matches name prefixes without accents or case, and postcodes', () {
      expect(g.search('epin').first.label, 'Épinal (88000)');
      expect(g.search('TOUL').first.insee, '54528');
      expect(g.search('pont a mou').first.name, 'Pont-à-Mousson');
      expect(g.search('vandoeuvre').first.name, 'Vandœuvre-lès-Nancy');
      final byPostcode = g.search('54200', limit: 100);
      expect(byPostcode.map((c) => c.insee), containsAll(['54528', '54288']));
      expect(byPostcode.every((c) => c.postcodes.any((p) => p.startsWith('54200'))), isTrue);
      expect(g.search('autrey').map((c) => c.departementCode), containsAll(['54', '88']));
      expect(g.search(''), isEmpty);
      expect(g.search('zzzz'), isEmpty);
      expect(g.search('a', limit: 5), hasLength(5));
    });

    test('lists the covered départements before the margin', () {
      final hits = g.search('a', limit: 3000);
      final firstMargin = hits.indexWhere((c) => !c.core);
      expect(hits.skip(firstMargin).every((c) => !c.core), isTrue);
    });
  });

  group('autofill', () {
    NestDraft blank() => NestDraft.blank('n1', 2026);

    test('fills empty fields silently and marks them automatic', () {
      final d = blank();
      final a = PlaceAutofill()..apply(d, _toul, localCode: _code);
      expect((d.communeInsee, d.lieuDit, d.localCode), ('54528', 'le Grand Pré', 'Toul-26-1'));
      expect(a.isAuto(PlaceField.commune, d.communeInsee), isTrue);
      expect(a.isAuto(PlaceField.lieuDit, d.lieuDit), isTrue);
      expect(a.outOfArea, isFalse);
    });

    test('follows the position while fields stay automatic', () {
      final d = blank();
      PlaceAutofill()
        ..apply(d, _toul, localCode: _code)
        ..apply(d, _lagney, localCode: _code);
      expect((d.communeInsee, d.lieuDit, d.localCode), ('54288', 'les Plantes', 'Lagney-26-1'));
    });

    test('a user edit is never overwritten by a later automatic fill', () {
      final d = blank();
      final a = PlaceAutofill()..apply(d, _toul, localCode: _code);
      d
        ..communeInsee = '54395'
        ..lieuDit = 'Mon champ'
        ..localCode = 'A-01';
      a.apply(d, _lagney, localCode: _code);
      expect((d.communeInsee, d.lieuDit, d.localCode), ('54395', 'Mon champ', 'A-01'));
      expect(a.isAuto(PlaceField.commune, d.communeInsee), isFalse);
      expect(a.differs(d), isTrue);
    });

    test('a commune picked from the list stays even when it equals the automatic one', () {
      final d = blank();
      final a = PlaceAutofill()..apply(d, _toul, localCode: _code);
      a.markEdited(PlaceField.commune);
      expect(a.isAuto(PlaceField.commune, d.communeInsee), isFalse);
      a.apply(d, _lagney, localCode: _code);
      expect(d.communeInsee, '54528');
    });

    test('the explicit action overwrites commune and lieu-dit, never the local code', () {
      final d = blank()
        ..communeInsee = '54395'
        ..lieuDit = 'Mon champ'
        ..localCode = 'A-01';
      final a = PlaceAutofill()..apply(d, _lagney, force: true, localCode: _code);
      expect((d.communeInsee, d.lieuDit, d.localCode), ('54288', 'les Plantes', 'A-01'));
      expect(a.differs(d), isFalse);
      PlaceAutofill().apply(d..lieuDit = 'Mon champ', Place(_lagney.commune, null), force: true);
      expect(d.lieuDit, 'Mon champ');
    });

    test('existing record values count as user values', () {
      final d = blank()
        ..communeInsee = '54395'
        ..lieuDit = 'Lieu fictif';
      PlaceAutofill().apply(d, _toul);
      expect((d.communeInsee, d.lieuDit), ('54395', 'Lieu fictif'));
    });

    test('outside the area automatic values are cleared, user ones kept', () {
      final d = blank();
      final a = PlaceAutofill()..apply(d, _toul, localCode: _code);
      d.lieuDit = 'Mon champ';
      a.apply(d, null, localCode: _code);
      expect((d.communeInsee, d.lieuDit, d.localCode), ('', 'Mon champ', ''));
      expect(a.outOfArea, isTrue);
    });
  });

  group('local code', () {
    test('shortens commune names', () {
      expect(shortCommune('Toul'), 'Toul');
      expect(shortCommune('Pont-à-Mousson'), 'Pont-a-Mousson');
      expect(shortCommune('Saint-Nicolas-de-Port'), 'St-Nicolas-de-Port');
      expect(shortCommune('Vandœuvre-lès-Nancy'), 'Vandoeuvre-les-Nancy');
      expect(shortCommune("L'Étanche"), 'L-Etanche');
      expect(shortCommune('Dommartin-lès-Remiremont-sur-Moselle').length, lessThanOrEqualTo(20));
    });

    test('numbers by author and season and stays unique', () {
      expect(suggestLocalCode(communeName: 'Toul', seasonYear: 2026, mine: const []), 'Toul-26-1');
      const mine = [
        (code: 'A-01', year: 2026),
        (code: null, year: 2026),
        (code: 'Toul-25-1', year: 2025),
      ];
      expect(suggestLocalCode(communeName: 'Toul', seasonYear: 2026, mine: mine), 'Toul-26-3');
      expect(
        suggestLocalCode(
          communeName: 'Toul',
          seasonYear: 2026,
          mine: [...mine, (code: 'toul-26-3', year: 2024), (code: 'Toul-26-4', year: 2024)],
        ),
        'Toul-26-5',
      );
    });
  });

  group('online lookup', () {
    test('runs only when called, with coordinates rounded to 3 decimals', () async {
      final calls = <Uri>[];
      final lookup = OnlinePlaceLookup((uri) async {
        calls.add(uri);
        if (uri.host == 'geo.api.gouv.fr') {
          return jsonDecode(
            '[{"nom":"Commune fictive","code":"21231","codesPostaux":["21000"],'
            '"departement":{"code":"21","nom":"Côte-d’Or"},"region":{"code":"27","nom":"Bourgogne-Franche-Comté"}}]',
          );
        }
        return jsonDecode(
          '{"features":[{"properties":{"toponym":"Commune fictive","category":["administratif"],"distance":300}},'
          '{"properties":{"toponym":"les Prés Fictifs","category":["lieu-dit non habité"],"distance":420}}]}',
        );
      });
      expect(calls, isEmpty);
      final p = (await lookup.lookup(47.3221567, 5.0412345))!;
      expect(calls.map((u) => (u.host, u.queryParameters['lat'], u.queryParameters['lon'])), [
        ('geo.api.gouv.fr', '47.322', '5.041'),
        ('data.geopf.fr', '47.322', '5.041'),
      ]);
      expect((p.commune.insee, p.commune.label, p.commune.departementName), ('21231', 'Commune fictive (21000)', 'Côte-d’Or'));
      expect((p.lieuDit!.name, p.lieuDit!.distanceM), ('les Prés Fictifs', 420));
    });

    test('no commune gives null, a lieu-dit failure is tolerated', () async {
      expect(await OnlinePlaceLookup((_) async => <Object?>[]).lookup(0, 0), isNull);
      final p = await OnlinePlaceLookup((uri) async {
        if (uri.host == 'data.geopf.fr') throw StateError('down');
        return [
          {'nom': 'X', 'code': '21231'},
        ];
      }).lookup(47.3, 5.0);
      expect((p!.commune.insee, p.lieuDit), ('21231', null));
    });
  });
}
