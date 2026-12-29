
import 'package:dio/dio.dart';
import 'dart:ui' show Tristate;
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart' show ScaffoldMessenger;
import 'package:sauvbusard/core/reference/territory.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/connectivity_service.dart';
import 'package:sauvbusard/core/device/external_navigator.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/map_tiles.dart' show Basemap;
import 'package:sauvbusard/features/map/map_keys.dart';

import 'map_test_support.dart';

Future<({int status, Object? body})> _online(RequestOptions o) async {
  switch (o.path) {
    case '/observations':
      return (
        status: 200,
        body: {
          'items': [
            observationJson('OBS_A', lat: 48.69, lon: 6.0),
            observationJson(
              'OBS_B',
              lat: 48.69,
              lon: 6.4,
              species: 'cyaneus',
              observedAt: '2026-05-10T08:00:00Z',
            ),
          ],
          'next_cursor': null,
        },
      );
    case '/nests':
      return (
        status: 200,
        body: {
          'items': [nestJson('NEST_A', lat: 48.85, lon: 6.18)],
          'next_cursor': null,
        },
      );
    case '/sectors':
      return (
        status: 200,
        body: {
          'type': 'FeatureCollection',
          'features': [
            {
              'type': 'Feature',
              'id': 'sector-1',
              'properties': {
                'name': 'SECTOR_NORD',
                'coordinator_pseudonyms': <String>[],
              },
              'geometry': {
                'type': 'Polygon',
                'coordinates': [
                  [
                    [6.0, 48.6],
                    [6.4, 48.6],
                    [6.4, 48.9],
                    [6.0, 48.6],
                  ],
                ],
              },
            },
          ],
        },
      );
  }
  return (status: 404, body: {'code': 'not_found', 'status': 404});
}

FakeHandler _withObservation(Map<String, dynamic> json) => (o) async {
  if (o.path == '/observations/${json['id']}') {
    return (status: 200, body: json);
  }
  return _online(o);
};

String _countText(WidgetTester tester) => (tester.widget<Text>(
  find.descendant(of: qa(MapKeys.count), matching: find.byType(Text)),
)).data!;

Future<void> dismissSnack(WidgetTester tester) async {
  ScaffoldMessenger.of(tester.element(qa(MapKeys.view))).hideCurrentSnackBar();
  await settle(tester);
}

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  testWidgets('shows community data, toggles layers and filters, opens popup', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);

    expect(qa(MapKeys.view), findsOneWidget);
    expect(qa(MapKeys.cluster), findsOneWidget);
    expect(_countText(tester), 'Observations : 2 · Nids : 1');
    expect(qa(MapKeys.marker('OBS_A')), findsOneWidget);
    expect(qa(MapKeys.marker('NEST_A')), findsOneWidget);
    expect(qa(MapKeys.cacheNotice), findsNothing);

    await tapKey(tester, MapKeys.legendToggle);
    expect(qa(MapKeys.legendPanel), findsOneWidget);
    await tapKey(tester, MapKeys.layerSpecies('pygargus'));
    expect(_countText(tester), 'Observations : 1 · Nids : 0');
    expect(qa(MapKeys.marker('OBS_A')), findsNothing);
    await tapKey(tester, MapKeys.layerSpecies('pygargus'));
    expect(_countText(tester), 'Observations : 2 · Nids : 1');

    await tapKey(tester, MapKeys.layerNests);
    expect(_countText(tester), 'Observations : 2 · Nids : 0');
    await tapKey(tester, MapKeys.layerNestStatus('protected'));
    expect(_countText(tester), 'Observations : 2 · Nids : 1');

    await tapKey(tester, MapKeys.legendClose);
    expect(qa(MapKeys.legendPanel), findsNothing);
    expect(find.text('SECTOR_NORD'), findsNothing);
    await tapKey(tester, MapKeys.legendToggle);
    await tapKey(tester, MapKeys.layerSectors);
    await tapKey(tester, MapKeys.period30d);
    expect(_countText(tester), 'Observations : 1 · Nids : 1');
    await tapKey(tester, MapKeys.periodSeason);
    expect(_countText(tester), 'Observations : 2 · Nids : 1');
    await tapKey(tester, MapKeys.periodAll);
    await tapKey(tester, MapKeys.legendClose);
    expect(qa(MapKeys.legendPanel), findsNothing);
    expect(find.text('SECTOR_NORD'), findsOneWidget);

    await tapKey(tester, MapKeys.layersQuick);
    await tapKey(tester, MapKeys.layersQuick);

    await tapKey(tester, MapKeys.marker('OBS_A'));
    expect(qa(MapKeys.popup), findsOneWidget);
    expect(find.text('Busard cendré'), findsWidgets);
    expect(find.text('par obs_bruno'), findsOneWidget);
    expect(find.textContaining('Score de fiabilité'), findsNothing);
    expect(find.text('2 fiables, 1 douteuse'), findsOneWidget);
    expect(qa(MapKeys.popupOpen), findsOneWidget);
    await tapKey(tester, MapKeys.popupClose);
    expect(qa(MapKeys.popup), findsNothing);

    await tapKey(tester, MapKeys.marker('NEST_A'));
    expect(qa(MapKeys.popup), findsOneWidget);
    expect(find.textContaining('Nid'), findsWidgets);

    await disposeApp(tester);
  });

  testWidgets('the map opens fitted on the active territory', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final bounds = LatLngBounds(const LatLng(48.0, 5.0), const LatLng(49.0, 6.0));
    await tester.pumpWidget(
      appWith(
        db,
        _online,
        fitTerritory: true,
        extra: [territoryBoundsProvider.overrideWithValue(bounds)],
      ),
    );
    await settle(tester);
    final camera = MapCamera.of(
      tester.element(find.byType(MobileLayerTransformer).first),
    );
    expect(camera.center.latitude, closeTo(48.5, 0.2));
    expect(camera.center.longitude, closeTo(5.5, 0.2));
    expect(camera.visibleBounds.contains(const LatLng(48.0, 5.0)), isTrue);
    expect(camera.visibleBounds.contains(const LatLng(49.0, 6.0)), isTrue);
    await disposeApp(tester);
  });

  testWidgets('offline map falls back to the cached data with its date', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await insertCachedObservation(
      db,
      observationJson('OBS_CACHED', lat: 48.69, lon: 6.18),
      DateTime.utc(2026, 6, 14, 10),
    );
    await tester.pumpWidget(
      appWith(
        db,
        (_) async => throw DioException.connectionError(
          requestOptions: RequestOptions(),
          reason: 'offline',
        ),
      ),
    );
    await settle(tester);

    expect(qa(MapKeys.cacheNotice), findsOneWidget);
    expect(find.textContaining('Données du 14/06 à'), findsOneWidget);
    expect(qa(MapKeys.marker('OBS_CACHED')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('going offline after a live load shows the cache notice', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final connectivity = FakeConnectivity();
    await tester.pumpWidget(
      appWith(
        db,
        _online,
        extra: [connectivityProvider.overrideWithValue(connectivity)],
      ),
    );
    await settle(tester);
    expect(qa(MapKeys.cacheNotice), findsNothing);

    connectivity.setOnline(false);
    await settle(tester);

    expect(qa(MapKeys.cacheNotice), findsOneWidget);
    expect(find.textContaining('Données du'), findsOneWidget);
    expect(qa(MapKeys.marker('OBS_A')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the freshness chip shows the data time and reloads on tap', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var loads = 0;
    await tester.pumpWidget(
      appWith(db, (o) {
        if (o.path == '/observations') loads++;
        return _online(o);
      }),
    );
    await settle(tester);
    final before = loads;
    expect(qa(MapKeys.refresh), findsOneWidget);
    expect(qa(MapKeys.cacheNotice), findsNothing);
    expect(find.textContaining('Données de '), findsOneWidget);
    await tapKey(tester, MapKeys.refresh);
    await settle(tester);
    expect(loads, before + 1);
    await disposeApp(tester);
  });

  testWidgets('a refresh that falls back to the cache says so', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var offline = false;
    await tester.pumpWidget(
      appWith(db, (o) async {
        if (offline) {
          throw DioException.connectionError(
            requestOptions: o,
            reason: 'offline',
          );
        }
        return _online(o);
      }),
    );
    await settle(tester);
    offline = true;
    await tapKey(tester, MapKeys.refresh);
    await settle(tester);
    expect(find.textContaining('Toujours hors ligne, données du'), findsOneWidget);
    expect(qa(MapKeys.cacheNotice), findsOneWidget);
    expect(qa(MapKeys.refresh), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('a touched marker is selected, lifted above the preview and hides the controls', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);
    expect(qa(MapKeys.layersQuick), findsOneWidget);
    expect(
      tester.getSemantics(qa(MapKeys.marker('OBS_A'))).flagsCollection.isSelected,
      isNot(Tristate.isTrue),
    );

    await tapKey(tester, MapKeys.marker('OBS_A'));
    expect(
      tester.getSemantics(qa(MapKeys.marker('OBS_A'))).flagsCollection.isSelected,
      Tristate.isTrue,
    );
    final camera = MapCamera.of(tester.element(find.byType(TileLayer).first));
    final y = camera.latLngToScreenOffset(const LatLng(48.69, 6.0)).dy;
    expect(y, lessThan(camera.size.height * 0.55));
    expect(qa(MapKeys.layersQuick), findsNothing);
    expect(qa(MapKeys.myLocation), findsNothing);
    expect(qa(MapKeys.legendToggle), findsNothing);

    await tapKey(tester, MapKeys.popupClose);
    expect(qa(MapKeys.layersQuick), findsOneWidget);
    expect(qa(MapKeys.myLocation), findsOneWidget);
    expect(qa(MapKeys.legendToggle), findsOneWidget);
    semantics.dispose();
    await disposeApp(tester);
  });

  testWidgets('a filter that hides everything offers to reset it', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);
    expect(qa(MapKeys.filteredEmpty), findsNothing);
    await tapKey(tester, MapKeys.legendToggle);
    await tapKey(tester, MapKeys.layerSpecies('pygargus'));
    await tapKey(tester, MapKeys.layerSpecies('cyaneus'));
    await tapKey(tester, MapKeys.legendClose);
    expect(qa(MapKeys.filteredEmpty), findsOneWidget);
    expect(find.text('Rien avec ces filtres'), findsOneWidget);
    await tapKey(tester, MapKeys.filteredEmptyReset);
    expect(qa(MapKeys.filteredEmpty), findsNothing);
    expect(qa(MapKeys.marker('OBS_A')), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('an empty community map says so without a reset button', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      appWith(db, (o) async {
        if (o.path == '/observations' || o.path == '/nests') {
          return (status: 200, body: {'items': <Object>[], 'next_cursor': null});
        }
        return _online(o);
      }),
    );
    await settle(tester);
    expect(qa(MapKeys.empty), findsOneWidget);
    expect(qa(MapKeys.filteredEmpty), findsNothing);
    expect(qa(MapKeys.filteredEmptyReset), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('position failures name the cause and offer to retry', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    final location = FakeLocationService(
      permission: LocationPermissionState.denied,
    );
    await tester.pumpWidget(
      appWith(
        db,
        _online,
        extra: [locationServiceProvider.overrideWithValue(location)],
      ),
    );
    await settle(tester);
    expect(tester.getSemantics(qa(MapKeys.myLocation)).value, isEmpty);

    await tapKey(tester, MapKeys.myLocation);
    expect(find.textContaining('Localisation refusée'), findsOneWidget);
    expect(qa(MapKeys.positionRetry), findsOneWidget);

    await dismissSnack(tester);
    location.setPermission(LocationPermissionState.deniedForever);
    await tapKey(tester, MapKeys.myLocation);
    expect(find.textContaining('Localisation refusée'), findsOneWidget);

    await dismissSnack(tester);
    location.setPermission(LocationPermissionState.serviceDisabled);
    await tapKey(tester, MapKeys.myLocation);
    expect(find.textContaining('Localisation désactivée'), findsOneWidget);

    await dismissSnack(tester);
    location
      ..setPermission(LocationPermissionState.granted)
      ..setPosition(null);
    await tapKey(tester, MapKeys.myLocation);
    expect(find.text('Aucun signal GPS pour l\'instant'), findsOneWidget);

    location.setPosition(const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 8));
    await tapKey(tester, MapKeys.positionRetry);
    expect(
      tester.getSemantics(qa(MapKeys.myLocation)).value,
      'Centrée sur votre position',
    );
    await tapKey(tester, MapKeys.myLocation);
    expect(
      tester.getSemantics(qa(MapKeys.myLocation)).value,
      'Suit votre position',
    );
    semantics.dispose();
    await disposeApp(tester);
  });

  testWidgets('my position button centres the map without GPS polling', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);
    await tapKey(tester, MapKeys.myLocation);
    expect(qa(MapKeys.view), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('stacked markers open a chooser then the preview', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Future<({int status, Object? body})> stacked(RequestOptions o) async {
      if (o.path == '/observations') {
        return (
          status: 200,
          body: {
            'items': [
              observationJson(
                'S_NEW',
                lat: 48.69,
                lon: 6.18,
                observedAt: '2026-06-02T08:00:00Z',
              ),
              observationJson(
                'S_OLD',
                lat: 48.69,
                lon: 6.18,
                species: 'cyaneus',
              ),
            ],
            'next_cursor': null,
          },
        );
      }
      return _online(o);
    }

    await tester.pumpWidget(appWith(db, stacked));
    await settle(tester);

    expect(qa(MapKeys.marker('S_NEW')), findsNothing);
    await tapKey(tester, MapKeys.marker('stack.S_NEW'));
    expect(qa(MapKeys.stackSheet), findsOneWidget);
    expect(find.text('2 éléments ici'), findsOneWidget);
    expect(qa(MapKeys.stackItem('S_OLD')), findsOneWidget);
    await tapKey(tester, MapKeys.stackItem('S_OLD'));
    expect(qa(MapKeys.stackSheet), findsNothing);
    expect(qa(MapKeys.popup), findsOneWidget);
    expect(find.text('Busard Saint-Martin'), findsWidgets);
    await disposeApp(tester);
  });

  testWidgets('a nest on the same spot as an observation is announced', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    Future<({int status, Object? body})> mixed(RequestOptions o) async {
      if (o.path == '/observations') {
        return (
          status: 200,
          body: {
            'items': [observationJson('M_OBS', lat: 48.69, lon: 6.18)],
            'next_cursor': null,
          },
        );
      }
      if (o.path == '/nests') {
        return (
          status: 200,
          body: {
            'items': [nestJson('M_NEST', lat: 48.69, lon: 6.18)],
            'next_cursor': null,
          },
        );
      }
      return _online(o);
    }

    await tester.pumpWidget(appWith(db, mixed));
    await settle(tester);

    expect(
      find.bySemanticsLabel('2 éléments à cette position dont 1 nid(s)'),
      findsOneWidget,
    );
    await tapKey(tester, MapKeys.marker('stack.M_OBS'));
    expect(find.text('2 éléments ici dont 1 nid(s)'), findsOneWidget);
    expect(qa(MapKeys.stackItem('M_NEST')), findsOneWidget);
    semantics.dispose();
    await disposeApp(tester);
  });

  testWidgets('base layer switches in one or two taps and is remembered', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    Basemap shown() => tester.widget<TileLayer>(find.byType(TileLayer).first).key == const ValueKey(Basemap.ortho)
        ? Basemap.ortho
        : Basemap.plan;

    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);
    expect(shown(), Basemap.plan);
    expect(tester.getSemantics(qa(MapKeys.layersQuick)).label, contains('Photo aérienne'));

    await tapKey(tester, MapKeys.layersQuick);
    expect(shown(), Basemap.ortho);
    expect(tester.getSemantics(qa(MapKeys.layersQuick)).label, contains('Plan'));

    expect(tester.takeException(), isNull);
    await disposeApp(tester);

    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);
    expect(shown(), Basemap.ortho);
    semantics.dispose();
    await disposeApp(tester);
  });

  testWidgets('the filters button flags an active period', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);
    expect(tester.getSemantics(qa(MapKeys.legendToggle)).label, isNot(contains('Filtres actifs')));
    await tapKey(tester, MapKeys.legendToggle);
    await tapKey(tester, MapKeys.period30d);
    await tapKey(tester, MapKeys.legendClose);
    expect(tester.getSemantics(qa(MapKeys.legendToggle)).label, contains('Filtres actifs'));
    semantics.dispose();
    await disposeApp(tester);
  });

  testWidgets('filters reset restores every layer and the period', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _online));
    await settle(tester);
    await tapKey(tester, MapKeys.legendToggle);
    await tapKey(tester, MapKeys.period30d);
    await tapKey(tester, MapKeys.layerSpecies('pygargus'));
    expect(_countText(tester), 'Observations : 0 · Nids : 0');
    await tapKey(tester, MapKeys.filterReset);
    expect(_countText(tester), 'Observations : 2 · Nids : 1');
    await disposeApp(tester);
  });

  testWidgets('position button cycles centre, follow, free', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final location = FakeLocationService(
      position: const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 8),
    );
    await tester.pumpWidget(
      appWith(
        db,
        _online,
        extra: [locationServiceProvider.overrideWithValue(location)],
      ),
    );
    await settle(tester);
    await tapKey(tester, MapKeys.myLocation);
    await tapKey(tester, MapKeys.myLocation);
    location.setPosition(const GeoFix(lat: 48.70, lon: 5.95, accuracyM: 8));
    await settle(tester);
    final camera = MapCamera.of(tester.element(find.byType(TileLayer).first));
    expect(camera.center.latitude, closeTo(48.70, 0.001));
    await tapKey(tester, MapKeys.myLocation);
    location.setPosition(const GeoFix(lat: 48.80, lon: 6.05, accuracyM: 8));
    await settle(tester);
    final after = MapCamera.of(tester.element(find.byType(TileLayer).first));
    expect(after.center.latitude, closeTo(48.70, 0.001));
    await disposeApp(tester);
  });

  testWidgets('a marker under my position dot still opens its popup', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final location = FakeLocationService(
      position: const GeoFix(lat: 48.69, lon: 6.0, accuracyM: 8),
    );
    await tester.pumpWidget(
      appWith(
        db,
        _online,
        extra: [locationServiceProvider.overrideWithValue(location)],
      ),
    );
    await settle(tester);
    await tapKey(tester, MapKeys.myLocation);
    await tester.tapAt(tester.getCenter(qa(MapKeys.view)));
    await settle(tester);
    expect(qa(MapKeys.popup), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets(
    'join screen shows distance, bearing and opens external navigation',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final navigator = RecordingExternalNavigator();
      final location = FakeLocationService(
        position: const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 8),
      );
      await tester.pumpWidget(
        appWith(
          db,
          _withObservation(observationJson('OBS_J', lat: 48.70, lon: 5.92)),
          extra: [
            externalNavigatorProvider.overrideWithValue(navigator),
            locationServiceProvider.overrideWithValue(location),
          ],
        ),
      );
      await settle(tester);
      final context = tester.element(qa(MapKeys.view));
      GoRouter.of(context).push('/join/OBS_J');
      await settle(tester);

      expect(qa(MapKeys.joinScreen), findsOneWidget);
      expect(find.textContaining('3,'), findsOneWidget);
      expect(qa(MapKeys.joinBearing), findsOneWidget);
      expect(find.textContaining('°'), findsOneWidget);

      location.setPosition(const GeoFix(lat: 48.69, lon: 5.905, accuracyM: 8));
      await settle(tester);
      expect(find.textContaining('1,'), findsOneWidget);

      await tapKey(tester, MapKeys.joinOpenExternal);
      expect(qa(MapKeys.joinExternalOpened), findsOneWidget);
      expect(navigator.last.toString(), contains('48.70000,5.92000'));
      await disposeApp(tester);
    },
  );

  testWidgets('join is offered for a sensitive observation', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      appWith(
        db,
        _withObservation(
          observationJson(
            'OBS_S',
            lat: 48.70,
            lon: 5.92,
            breeding: 6,
          ),
        ),
      ),
    );
    await settle(tester);
    GoRouter.of(tester.element(qa(MapKeys.view))).push('/join/OBS_S');
    await settle(tester);
    expect(qa(MapKeys.joinOpenExternal), findsOneWidget);
    await disposeApp(tester);
  });
}
