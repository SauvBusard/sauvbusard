import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/field_days/field_days_keys.dart';

import '../../support/feature_app.dart';
import '../../support/test_app.dart';
import 'field_days_support.dart';

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(
    find.descendant(of: qa(key), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

String _textOf(WidgetTester tester, String key) {
  final texts = find.descendant(of: qa(key), matching: find.byType(Text));
  return [for (final t in texts.evaluate()) (t.widget as Text).data ?? ''].join(' ');
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('picks a commune by name and patches /me with its centroid', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final patches = <Map<String, dynamic>>[];
    final centroid = testGazetteer.centroidOf('54528')!;
    final app = FeatureApp(db, (RequestOptions o) async {
      if (o.method == 'PATCH' && o.uri.path.endsWith('/me')) {
        patches.add(Map<String, dynamic>.from(o.data as Map));
        return (
          status: 200,
          body: {
            ...testUser.toJson(),
            'home_commune': {
              'insee': '54528',
              'name': 'Toul',
              'lat': centroid.lat,
              'lon': centroid.lon,
            },
          },
        );
      }
      return (status: 200, body: <String, Object?>{});
    });
    await app.open(tester, '/settings/home-commune');

    expect(_textOf(tester, FieldDaysKeys.communeCurrent), 'Aucune');
    expect(qa(FieldDaysKeys.communeClear), findsNothing);
    await _type(tester, FieldDaysKeys.communeInput, 'toul');
    expect(qa(FieldDaysKeys.communeOption('54528')), findsOneWidget);
    await tester.tap(qa(FieldDaysKeys.communeOption('54528')));
    await settle(tester);

    expect(patches.single['home_commune'], {
      'insee': '54528',
      'name': 'Toul',
      'lat': centroid.lat,
      'lon': centroid.lon,
    });
    await disposeApp(tester);
  });

  testWidgets('clears the commune with a null patch', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final patches = <Map<String, dynamic>>[];
    final app = FeatureApp(
      db,
      (RequestOptions o) async {
        if (o.method == 'PATCH') {
          patches.add(Map<String, dynamic>.from(o.data as Map));
          return (status: 200, body: testUser.toJson());
        }
        return (status: 200, body: <String, Object?>{});
      },
      session: sessionWithHome(),
    );
    await app.open(tester, '/settings/home-commune');

    expect(_textOf(tester, FieldDaysKeys.communeCurrent), 'Commune choisie : Toul');
    await tester.tap(qa(FieldDaysKeys.communeClear));
    await settle(tester);

    expect(patches.single, {'home_commune': null});
    await disposeApp(tester);
  });

  testWidgets('offline shows the network error and keeps the commune', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = FeatureApp(
      db,
      (RequestOptions o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'offline',
      ),
      session: sessionWithHome(),
    );
    await app.open(tester, '/settings/home-commune');

    await tester.tap(qa(FieldDaysKeys.communeClear));
    await settle(tester);

    expect(_textOf(tester, FieldDaysKeys.communeError), contains('Pas de connexion'));
    final user = (app.container(tester).read(sessionProvider) as SessionSignedIn).user;
    expect(user.homeCommune?.insee, '54528');
    await disposeApp(tester);
  });
}
