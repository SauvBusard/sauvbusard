import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/reference/territory.dart';
import 'package:sauvbusard/features/nests/nest_lifecycle.dart';
import 'package:sauvbusard/features/nests/places.dart';
import 'package:sauvbusard/features/nests/territory_notice.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/test_app.dart';

final _margin = testGazetteer.communes.firstWhere((c) => !c.core);
final _marginAt = testGazetteer.centroidOf(_margin.insee)!;

Widget _notice(double lat, double lon, {Territory? territory}) {
  LocaleSettings.setLocale(AppLocale.fr);
  return TranslationProvider(
    child: ProviderScope(
      overrides: [
        gazetteerProvider.overrideWith((ref) async => testGazetteer),
        if (territory != null) territoryProvider.overrideWithValue(territory),
      ],
      child: MaterialApp(
        home: Scaffold(body: TerritoryNotice(lat: lat, lon: lon)),
      ),
    ),
  );
}

void main() {
  group('Territory', () {
    test('defaults to 54, 55 and 88 when the reference has none', () {
      expect(Territory.fromJson(null).codes, ['54', '55', '88']);
      expect(Territory.fromJson(<String, dynamic>{}).label, 'Meurthe-et-Moselle, Meuse, Vosges');
      final ref = Reference.fromJson(<String, dynamic>{});
      expect(ref.territory.codes, ['54', '55', '88']);
    });

    test('reads the territory announced by the server', () {
      final t = Territory.fromJson({
        'departements': ['54', '57'],
        'label_fr': 'Meurthe-et-Moselle, Moselle',
      });
      expect(t.codes, ['54', '57']);
      expect(t.message, 'Hors du territoire suivi : Meurthe-et-Moselle, Moselle');
      expect(Reference.fromJson({'territory': {'departements': ['57'], 'label_fr': 'Moselle'}}).territory.contains('57'), isTrue);
    });

    test('outsideTerritory is known only where the offline geodata knows the commune', () {
      const t = Territory.fallback;
      expect(outsideTerritory(testGazetteer, t, 48.6921, 6.1844), isNull);
      expect(outsideTerritory(testGazetteer, t, _marginAt.lat, _marginAt.lon), isNotNull);
      expect(outsideTerritory(testGazetteer, t, 48.8566, 2.3522), isNull);
      expect(outsideTerritory(null, t, _marginAt.lat, _marginAt.lon), isNull);
    });

    test('bounds fit the active départements only', () {
      final b = testGazetteer.boundsOf({'54', '55', '88'})!;
      expect(b.contains(LatLng(48.6921, 6.1844)), isTrue);
      expect(b.contains(LatLng(48.5734, 7.7521)), isFalse);
      final only88 = testGazetteer.boundsOf({'88'})!;
      expect(only88.north, lessThan(b.north));
      expect(testGazetteer.boundsOf({'99'}), isNull);
    });

    test('commune search keeps only the requested départements', () {
      final name = _margin.name;
      expect(testGazetteer.search(name, limit: 500).any((c) => c.insee == _margin.insee), isTrue);
      expect(
        testGazetteer.search(name, limit: 500, departements: {'54', '55', '88'}).any((c) => c.insee == _margin.insee),
        isFalse,
      );
      expect(testGazetteer.search('toul', departements: {'54'}).first.insee, '54528');
    });

    test('the outside filter matches only the nests flagged outside', () {
      expect(matchesFilter(NestFilter.outside, 'located', false, outside: true), isTrue);
      expect(matchesFilter(NestFilter.outside, 'located', false), isFalse);
      expect(matchesFilter(NestFilter.all, 'located', false), isTrue);
    });
  });

  group('TerritoryNotice', () {
    testWidgets('warns for a position in Moselle, names the territory', (tester) async {
      await tester.pumpWidget(_notice(_marginAt.lat, _marginAt.lon));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges'), findsOneWidget);
    });

    testWidgets('stays silent inside the territory and where the position is unknown', (tester) async {
      await tester.pumpWidget(_notice(48.6921, 6.1844));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hors du territoire'), findsNothing);
      await tester.pumpWidget(_notice(48.8566, 2.3522));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hors du territoire'), findsNothing);
    });

    testWidgets('follows an extended territory', (tester) async {
      await tester.pumpWidget(
        _notice(_marginAt.lat, _marginAt.lon, territory: Territory(codes: ['54', _margin.departementCode], label: 'Meurthe-et-Moselle, ${_margin.departementName}')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Hors du territoire'), findsNothing);
    });
  });
}
