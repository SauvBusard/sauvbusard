import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/join_screen.dart';
import 'package:sauvbusard/features/map/map_models.dart';
import 'package:sauvbusard/features/map/map_providers.dart';
import 'package:sauvbusard/features/map/map_screen.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';

Uint8List _stubTile(SbMode mode) {
  final base = switch (mode) {
    SbMode.light => [221, 230, 211],
    SbMode.dark => [28, 42, 36],
    SbMode.sun => [232, 238, 224],
  };
  final line = switch (mode) {
    SbMode.light => [200, 212, 190],
    SbMode.dark => [40, 58, 50],
    SbMode.sun => [206, 216, 196],
  };
  final image = img.Image(width: 256, height: 256);
  for (final pixel in image) {
    final onLine = pixel.x % 128 == 0 || pixel.y % 128 == 0;
    final c = onLine ? line : base;
    pixel
      ..r = c[0]
      ..g = c[1]
      ..b = c[2]
      ..a = 255;
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _StubTileProvider extends TileProvider {
  _StubTileProvider(this._bytes);

  final Uint8List _bytes;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) =>
      MemoryImage(_bytes);
}

Widget stubTileLayer(SbMode mode) => TileLayer(
  tileProvider: _StubTileProvider(_stubTile(mode)),
  urlTemplate: 'stub://{z}/{x}/{y}',
);

class FixedRemote extends RemoteMapNotifier {
  FixedRemote(this.data, {this.loading = false, this.fail = false});

  final MapData data;
  final bool loading;
  final bool fail;

  @override
  Future<MapData> build() async {
    if (loading) await Completer<void>().future;
    if (fail) throw StateError('offline');
    return data;
  }
}

MapObservation obs(
  String id,
  double lat,
  double lon, {
  String species = 'pygargus',
  String pseudonym = 'obs_bruno',
}) => MapObservation(
  id: id,
  lat: lat,
  lon: lon,
  species: species,
  observedAt: DateTime.utc(2026, 6, 1, 8, 15),
  breedingIndex: 1,
  count: 1,
  authorPseudonym: pseudonym,
  sex: 'male',
  score: 0.21,
);

MapNest nest(
  String id,
  double lat,
  double lon, {
  String status = 'protected',
  String species = 'pygargus',
}) => MapNest(
  id: id,
  lat: lat,
  lon: lon,
  species: species,
  status: status,
  seasonYear: 2026,
  authorPseudonym: 'obs_bruno',
);

MapData sampleData({bool fromCache = false}) => MapData(
  observations: [
    for (var i = 0; i < 6; i++)
      obs(
        'A$i',
        48.85 + i * 0.004,
        5.95 + (i % 3) * 0.006,
        species: [
          'pygargus',
          'cyaneus',
          'pygargus',
          'aeruginosus',
          'pygargus',
          'cyaneus',
        ][i],
      ),
    for (var i = 0; i < 3; i++)
      obs(
        'B$i',
        48.40 + i * 0.005,
        6.45,
        species: i == 0 ? 'macrourus' : 'pygargus',
      ),
    obs('OWN', 48.72, 6.20, pseudonym: 'obs_alice'),
    obs('PENDING', 48.60, 6.05, species: 'cyaneus', pseudonym: 'obs_alice'),
    obs('LONE', 48.95, 6.40, species: 'aeruginosus'),
    obs('UNK', 48.30, 6.55, species: 'unknown'),
    obs('S1', 48.62, 6.62, species: 'pygargus'),
    obs('S2', 48.62, 6.62, species: 'cyaneus'),
    obs('S3', 48.62, 6.62, species: 'maillardi'),
    obs('X1', 48.50, 5.85),
    obs('X2', 48.50, 5.85, species: 'cyaneus'),
  ],
  nests: [
    nest('N1', 48.55, 6.30),
    nest('N2', 48.65, 5.80, status: 'suspected', species: 'cyaneus'),
    nest('N3', 48.30, 6.05, status: 'fledged_cleared'),
    nest(
      'N4',
      48.80,
      6.55,
      status: 'located',
      species: 'aeruginosus',
    ),
    nest('N5', 48.50, 5.85, status: 'marked'),
  ],
  sectors: const [],
  fetchedAt: DateTime.utc(2026, 6, 14, 16, 20),
  fromCache: fromCache,
);

MapData denseData() {
  final random = math.Random(7);
  const species = [
    'pygargus',
    'cyaneus',
    'aeruginosus',
    'pygargus',
    'macrourus',
    'pygargus',
    'cyaneus',
    'unknown',
  ];
  double spread(double center, double span) =>
      center + (random.nextDouble() - 0.5) * span;
  return MapData(
    observations: [
      for (var i = 0; i < 105; i++)
        obs(
          'D$i',
          spread(48.69, 0.9),
          spread(6.18, 0.9),
          species: species[i % species.length],
          pseudonym: i % 11 == 0 ? 'obs_alice' : 'obs_bruno',
        ),
    ],
    nests: [
      for (var i = 0; i < 6; i++)
        nest(
          'DN$i',
          spread(48.69, 0.9),
          spread(6.18, 0.9),
          status: const [
            'protected',
            'suspected',
            'located',
            'marked',
            'protected',
            'fledged_cleared',
          ][i],
          species: species[i],
        ),
    ],
    sectors: const [],
    fetchedAt: DateTime.utc(2026, 6, 14, 16, 20),
  );
}

class MapScenario {
  const MapScenario({
    this.data,
    this.online = true,
    this.loading = false,
    this.fail = false,
  });

  final MapData? data;
  final bool online;
  final bool loading;
  final bool fail;
}

Widget mapApp(
  SbMode mode,
  double scale,
  MapScenario scenario, {
  required AppDatabase db,
}) {
  LocaleSettings.setLocale(AppLocale.fr);
  final data = scenario.data ?? sampleData();
  final overrides = <Override>[
    ...testOverrides(db),
    mapTileLayerProvider.overrideWithValue((_) => stubTileLayer(mode)),
    remoteMapProvider.overrideWith(
      () => FixedRemote(data, loading: scenario.loading, fail: scenario.fail),
    ),
    localMapObservationsProvider.overrideWith((ref) => Stream.value(const [])),
    localMapNestsProvider.overrideWith((ref) => Stream.value(const [])),
    mapPendingObservationIdsProvider.overrideWith(
      (ref) => Stream.value({'PENDING'}),
    ),
    onlineProvider.overrideWith((ref) => Stream.value(scenario.online)),
    syncStatusProvider.overrideWith((ref) => Stream.value(0)),
    syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
    locationServiceProvider.overrideWithValue(
      FakeLocationService(
        position: const GeoFix(lat: 48.70, lon: 5.90, accuracyM: 900),
      ),
    ),
  ];
  return TranslationProvider(
    child: ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeFor(mode),
        builder: (context, child) => MediaQuery(
          data: MediaQueryData(
            size: const Size(412, 892),
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: const AppShell(location: '/map', child: MapScreen()),
      ),
    ),
  );
}

Widget joinApp(
  SbMode mode,
  double scale, {
  required AppDatabase db,
  required AsyncValue<JoinTarget?> target,
  GeoFix? position = const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 8),
}) {
  LocaleSettings.setLocale(AppLocale.fr);
  return TranslationProvider(
    child: ProviderScope(
      overrides: [
        ...testOverrides(db),
        joinTargetProvider.overrideWith(
          (ref, id) => target.when(
            data: (v) => v,
            loading: () => Completer<JoinTarget?>().future,
            error: (e, _) => throw e,
          ),
        ),
        onlineProvider.overrideWith((ref) => Stream.value(true)),
        syncStatusProvider.overrideWith((ref) => Stream.value(0)),
        syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
        locationServiceProvider.overrideWithValue(
          FakeLocationService(position: position),
        ),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeFor(mode),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(412, 892),
            textScaler: TextScaler.linear(scale),
          ),
          child: const AppShell(
            location: '/join/J',
            child: JoinScreen(id: 'J'),
          ),
        ),
      ),
    ),
  );
}
