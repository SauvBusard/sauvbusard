import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:drift/drift.dart' show Value;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/app_prefs.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/auth/auth_keys.dart';
import 'package:sauvbusard/features/capture/capture_controller.dart';
import 'package:sauvbusard/features/capture/capture_keys.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/map/map_keys.dart';
import 'package:sauvbusard/features/map/map_providers.dart';
import 'package:sauvbusard/features/map/map_screen.dart' show mapTileLayerProvider;
import 'package:sauvbusard/features/nests/nest_record.dart';
import 'package:sauvbusard/features/nests/nests_keys.dart';
import 'package:sauvbusard/features/stats/stats_repository.dart';

import '../../test/core/ui/ui_test_support.dart';
import '../../test/features/auth/auth_support.dart' as auth show type, press, cardJson;
import '../../test/features/auth/membership_card_support.dart';
import '../../test/features/map/map_golden_support.dart' show FixedRemote, sampleData;
import '../../test/features/observations/obs_test_support.dart'
    show observationRow;
import '../../test/features/settings/settings_support.dart'
    show FakeServer, handlerOf;
import '../../test/features/stats/stats_golden_support.dart' show sampleBundle;
import '../../test/support/feature_app.dart';
import '../../test/support/test_app.dart';

class Target {
  const Target(
    this.name,
    this.dir,
    this.width,
    this.height,
    this.logicalWidth, {
    this.shots,
    this.marketing = false,
  });

  final String name;
  final String dir;
  final int width;
  final int height;
  final double logicalWidth;
  final List<String>? shots;
  final bool marketing;

  double get ratio => width / logicalWidth;
}

const _play = [
  'carte',
  'legende',
  'saisie',
  'nid',
  'stats',
  'inscription',
  'carte-sombre',
  'nid-sombre',
];
const _apple = [
  'carte',
  'legende',
  'saisie',
  'observations',
  'nid',
  'stats',
  'inscription',
  'attente',
  'securite',
  'plein-soleil',
];

const targets = [
  Target('play-phone', 'android/phone', 1080, 1920, 412, shots: _play, marketing: true),
  Target('play-tablet7', 'android/tablet7', 1200, 1920, 600, shots: _play),
  Target('play-tablet10', 'android/tablet10', 1600, 2560, 800, shots: _play),
  Target('ios-6.9', 'ios/iphone-6.9', 1290, 2796, 412, shots: _apple, marketing: true),
  Target('ios-6.5', 'ios/iphone-6.5', 1242, 2688, 412, shots: _apple),
  Target('ipad-13', 'ios/ipad-13', 2064, 2752, 1032, shots: _apple, marketing: true),
];

class Shot {
  const Shot(this.id, this.caption, this.dark, this.sun, this.run);

  final String id;
  final String caption;
  final bool dark;
  final bool sun;
  final Future<void> Function(Ctx c) run;
}

class Ctx {
  Ctx(this.tester, this.db, this.key, this.size);

  final WidgetTester tester;
  final AppDatabase db;
  final GlobalKey key;
  final Size size;

  Future<void> boot(FeatureApp app, String route) async {
    await tester.pumpWidget(RepaintBoundary(key: key, child: app.build()));
    await settle(tester);
    final container = app.container(tester);
    container.read(routerProvider).go(route);
    await settle(tester);
  }
}

final fixedClock = clockProvider.overrideWithValue(
  FixedClock(DateTime(2026, 6, 15, 10)),
);
final _online = onlineProvider.overrideWith((ref) => Stream.value(true));
final _idleSync = syncStatusProvider.overrideWith((ref) => Stream.value(0));

Future<({int status, Object? body})> notFound(dynamic _) async =>
    (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});

const _palette = [
  [226, 196, 70],
  [150, 178, 86],
  [196, 188, 120],
  [120, 160, 96],
  [214, 200, 140],
  [168, 192, 110],
  [232, 214, 96],
  [136, 170, 100],
];

Uint8List _tile(bool dark, int z, int x, int y) {
  final image = img.Image(width: 256, height: 256);
  const cells = 4;
  const cell = 256 ~/ cells;
  for (var cy = 0; cy < cells; cy++) {
    for (var cx = 0; cx < cells; cx++) {
      final gx = x * cells + cx;
      final gy = y * cells + cy;
      final h = (gx * 73856093) ^ (gy * 19349663) ^ (z * 83492791);
      final base = _palette[(h & 0x7fffffff) % _palette.length];
      final shade = ((h >> 5) & 15) - 8;
      var r = base[0] + shade;
      var g = base[1] + shade;
      var b = base[2] + shade;
      if (dark) {
        r = (r * 0.26).round();
        g = (g * 0.34).round();
        b = (b * 0.28).round();
      }
      img.fillRect(
        image,
        x1: cx * cell,
        y1: cy * cell,
        x2: (cx + 1) * cell,
        y2: (cy + 1) * cell,
        color: img.ColorRgb8(r.clamp(0, 255), g.clamp(0, 255), b.clamp(0, 255)),
      );
    }
  }
  final line = dark ? img.ColorRgb8(70, 84, 76) : img.ColorRgb8(250, 248, 238);
  for (var i = 0; i < cells; i++) {
    final gy = y * cells + i;
    if ((gy * 2654435761 >> 3) % 3 == 0) {
      img.drawLine(image, x1: 0, y1: i * cell, x2: 255, y2: i * cell, color: line, thickness: 3);
    }
    final gx = x * cells + i;
    if ((gx * 2246822519 >> 3) % 4 == 0) {
      img.drawLine(image, x1: i * cell, y1: 0, x2: i * cell, y2: 255, color: line, thickness: 3);
    }
  }
  return Uint8List.fromList(img.encodePng(image));
}

class _TileProvider extends TileProvider {
  _TileProvider(this.dark);

  final bool dark;

  @override
  ImageProvider getImage(TileCoordinates c, TileLayer options) =>
      MemoryImage(_tile(dark, c.z, c.x, c.y));
}

Uint8List fieldScene(int seed, {int width = 640, int height = 400}) {
  final image = img.Image(width: width, height: height);
  final horizon = (height * (0.52 + seed * 0.03)).round();
  for (final p in image) {
    if (p.y < horizon) {
      final k = p.y / horizon;
      p
        ..r = (118 + 100 * k).round()
        ..g = (170 + 60 * k).round()
        ..b = (232 - 10 * k).round();
    } else {
      final k = (p.y - horizon) / (height - horizon);
      final stripe = ((p.x * (0.6 + k * 2) + seed * 60) ~/ 28) % 2 == 0 ? 0 : 14;
      p
        ..r = (232 - 50 * k + stripe).round()
        ..g = (196 - 30 * k + stripe).round()
        ..b = (60 - 20 * k).round();
    }
    p.a = 255;
  }
  img.fillRect(
    image,
    x1: 0,
    y1: horizon - 10,
    x2: width,
    y2: horizon,
    color: img.ColorRgb8(70, 110, 80),
  );
  final cx = (width * (0.36 + seed * 0.12)).round();
  final cy = (height * 0.26).round();
  final dark = img.ColorRgb8(40, 44, 48);
  final w = (width * 0.07).round();
  for (final dir in [-1, 1]) {
    img.drawLine(image, x1: cx, y1: cy, x2: cx + dir * w, y2: cy - w ~/ 3, color: dark, thickness: 5);
    img.drawLine(image, x1: cx + dir * w, y1: cy - w ~/ 3, x2: cx + dir * w * 2, y2: cy + 2, color: dark, thickness: 4);
  }
  img.fillCircle(image, x: cx, y: cy, radius: 5, color: dark);
  return Uint8List.fromList(img.encodeJpg(image, quality: 88));
}

Uint8List fictionalCard() {
  const width = 960;
  const height = 600;
  final image = img.Image(width: width, height: height);
  img.fill(image, color: img.ColorRgb8(243, 246, 238));
  img.fillRect(image, x1: 0, y1: 0, x2: width, y2: 150, color: img.ColorRgb8(36, 104, 82));
  img.drawString(image, 'CARTE ADHERENT 2026', font: img.arial48, x: 40, y: 50, color: img.ColorRgb8(255, 255, 255));
  img.drawString(image, 'Camille Exemple', font: img.arial48, x: 40, y: 260, color: img.ColorRgb8(30, 40, 36));
  img.drawString(image, 'N. 000000', font: img.arial24, x: 40, y: 360, color: img.ColorRgb8(70, 80, 74));
  img.drawString(image, 'Association locale (exemple)', font: img.arial24, x: 40, y: 500, color: img.ColorRgb8(70, 80, 74));
  return Uint8List.fromList(img.encodeJpg(image, quality: 90));
}

Future<void> _prefs(AppDatabase db, {bool dark = false, bool sun = false}) async {
  if (dark) await db.kvDao.setPref(prefThemeMode, 'dark');
  if (sun) await db.kvDao.setPref(prefSunMode, 'true');
  if (!dark && !sun) await db.kvDao.setPref(prefThemeMode, 'light');
}

List<Override> _mapOverrides(bool dark) => [
  fixedClock,
  mapTileLayerProvider.overrideWithValue(
    (_) => TileLayer(tileProvider: _TileProvider(dark), urlTemplate: 'stub://{z}/{x}/{y}'),
  ),
  remoteMapProvider.overrideWith(() => FixedRemote(sampleData())),
  localMapObservationsProvider.overrideWith((ref) => Stream.value(const [])),
  localMapNestsProvider.overrideWith((ref) => Stream.value(const [])),
  mapPendingObservationIdsProvider.overrideWith((ref) => Stream.value(const <String>{})),
  _online,
  _idleSync,
  locationServiceProvider.overrideWithValue(
    FakeLocationService(position: const GeoFix(lat: 48.70, lon: 5.90, accuracyM: 12)),
  ),
];

Future<void> _tapKey(WidgetTester tester, String key) async {
  await tester.ensureVisible(qa(key));
  await tester.pump();
  await tester.tap(qa(key));
  await settle(tester);
}

Future<void> _mapShot(Ctx c, {required bool dark, bool legend = false}) async {
  await _prefs(c.db, dark: dark);
  final app = FeatureApp(c.db, notFound, extra: _mapOverrides(dark));
  await c.boot(app, '/map');
  if (legend) {
    await _tapKey(c.tester, MapKeys.legendToggle);
  } else {
    await _tapKey(c.tester, MapKeys.marker('OWN'));
  }
}

Future<void> _captureShot(Ctx c, {bool sun = false}) async {
  await _prefs(c.db, sun: sun);
  final app = FeatureApp(
    c.db,
    notFound,
    extra: [
      fixedClock,
      _online,
      _idleSync,
      locationServiceProvider.overrideWithValue(
        FakeLocationService(position: const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 6)),
      ),
    ],
  );
  await c.boot(app, '/capture');
  final container = app.container(c.tester);
  await c.tester.runAsync(() async {
    final controller = container.read(captureFormProvider(null).notifier)
      ..setSpecies('pygargus')
      ..setSex('male')
      ..setBreeding(5)
      ..setCountText('2')
      ..setNotes('Chasse au-dessus du colza, parade au nord du champ.');
    for (final seed in [0, 1]) {
      final bytes = fieldScene(seed, width: 480, height: 360);
      await controller.addPhoto(
        EncodedPhoto(bytes: bytes, thumb: bytes, width: 480, height: 360),
      );
    }
  });
  await settle(c.tester);
  await Scrollable.ensureVisible(
    c.tester.element(qa(CaptureKeys.photoAdd)),
    alignment: 0.55,
  );
  await settle(c.tester);
}

Future<void> _seedMine(AppDatabase db) async {
  final now = DateTime.utc(2026, 6, 15, 8);
  final rows = [
    ('A', 'pygargus', 'male', 3, 5, DateTime.utc(2026, 6, 15, 8, 2)),
    ('C', 'cyaneus', 'female', 2, 3, DateTime.utc(2026, 6, 14, 9, 20)),
    ('D', 'aeruginosus', 'male', 1, 2, DateTime.utc(2026, 6, 12, 18, 40)),
    ('E', 'pygargus', 'immature', 1, 1, DateTime.utc(2026, 6, 10, 6, 5)),
    ('F', 'cyaneus', 'male', 1, 4, DateTime.utc(2026, 6, 8, 7, 45)),
    ('G', 'macrourus', 'unknown', 1, 1, DateTime.utc(2026, 6, 5, 19, 10)),
  ];
  var i = 0;
  for (final r in rows) {
    await db.observationsDao.saveLocal(
      observationRow(r.$1, species: r.$2, sex: r.$3, count: r.$4, breeding: r.$5, at: r.$6),
      now: now,
    );
    if (r.$1 != 'A') await db.outboxDao.remove(OutboxEntity.observation, r.$1);
    if (i < 4) {
      await db.into(db.photosLocal).insert(
        PhotosLocalCompanion.insert(
          id: 'ph${r.$1}',
          observationId: Value(r.$1),
          createdAt: now,
          data: Value(fieldScene(i, width: 320, height: 240)),
        ),
      );
    }
    i++;
  }
}

Future<void> _nest(
  AppDatabase db,
  String id, {
  required String status,
  String species = 'pygargus',
  required String code,
  required String lieu,
  required String history,
  Map<String, Object?> extra = const {},
  DateTime? updated,
}) => db.into(db.nests).insert(
  NestsCompanion.insert(
    id: id,
    createdAt: DateTime.parse('2026-06-01T08:00:00Z'),
    updatedAt: updated ?? DateTime.parse('2026-06-15T08:00:00Z'),
    species: species,
    seasonYear: 2026,
    sheetType: 'NID',
    nestType: 'birth',
    status: status,
    lat: 48.69123,
    lon: 6.18456,
    authorId: Value(testUser.id),
    authorPseudonym: const Value('obs_alice'),
    localCode: Value(code),
    lieuDit: Value(lieu),
    communeInsee: Value(extra['commune'] as String?),
    statusHistory: Value(history),
    locationPrecision: const Value('exact'),
    protectionMethod: Value((extra['method'] as String?) ?? 'NON'),
    eggsCount: Value(extra['eggs'] as int?),
    chicksMax: Value(extra['chicks'] as int?),
    farmerAgreement: Value((extra['agreement'] as String?) ?? 'pending'),
    protectionMovesTotalM: const Value(0),
    habitat: Value(extra['habitat'] as String?),
    remarks: Value(extra['remarks'] as String?),
  ),
);

String _history(List<(String?, String, String)> events) {
  var i = 0;
  return '[${[
    for (final e in events)
      encodeEvent(id: 'e${i++}', from: e.$1, to: e.$2, at: DateTime.parse(e.$3), actor: 'obs_alice', note: null),
  ].join(',')}]';
}

Future<void> _seedNests(AppDatabase db) async {
  await _nest(
    db,
    'D4',
    status: 'marked',
    code: 'E-05',
    lieu: 'Champ des Vignes',
    updated: DateTime.parse('2026-06-13T08:00:00Z'),
    history: _history([
      (null, 'suspected', '2026-06-08T08:00:00Z'),
      ('suspected', 'located', '2026-06-10T08:00:00Z'),
      ('located', 'marked', '2026-06-13T08:00:00Z'),
    ]),
  );
  await _nest(
    db,
    'D5',
    status: 'suspected',
    species: 'aeruginosus',
    code: 'F-06',
    lieu: 'Les Roseaux',
    updated: DateTime.parse('2026-06-12T08:00:00Z'),
    history: _history([(null, 'suspected', '2026-06-12T08:00:00Z')]),
  );
  await _nest(
    db,
    'D1',
    status: 'protected',
    code: 'A-01',
    lieu: 'Le Grand Champ',
    extra: const {'method': 'CAG', 'eggs': 4, 'chicks': 3, 'agreement': 'yes', 'habitat': 'COL', 'remarks': 'Nid à 40 m de la lisière nord.'},
    history: _history([
      (null, 'suspected', '2026-06-02T08:00:00Z'),
      ('suspected', 'located', '2026-06-05T08:00:00Z'),
      ('located', 'marked', '2026-06-07T08:00:00Z'),
      ('marked', 'protected', '2026-06-10T08:00:00Z'),
    ]),
  );
  await db.into(db.nestVisits).insert(
    NestVisitsCompanion.insert(
      id: 'V1',
      nestId: 'D1',
      visitedAt: DateTime.parse('2026-06-14T08:00:00Z'),
      createdAt: DateTime.parse('2026-06-14T08:00:00Z'),
      updatedAt: DateTime.parse('2026-06-14T08:00:00Z'),
      eggsSeen: const Value(4),
      chicksSeen: const Value(0),
      notes: const Value('Couvaison en cours'),
    ),
  );
  for (var i = 0; i < 3; i++) {
    await db.into(db.photosLocal).insert(
      PhotosLocalCompanion.insert(
        id: 'P$i',
        nestId: const Value('D1'),
        data: Value(fieldScene(i, width: 360, height: 270)),
        createdAt: DateTime.parse('2026-06-1${i}T08:00:00Z'),
        uploadedAt: Value(DateTime.parse('2026-06-1${i}T09:00:00Z')),
      ),
    );
  }
  await _nest(
    db,
    'D2',
    status: 'located',
    species: 'cyaneus',
    code: 'B-02',
    lieu: 'Les Hauts de la Combe',
    updated: DateTime.parse('2026-06-14T08:00:00Z'),
    history: _history([
      (null, 'suspected', '2026-06-10T08:00:00Z'),
      ('suspected', 'located', '2026-06-14T08:00:00Z'),
    ]),
  );
  await _nest(
    db,
    'D3',
    status: 'fledged_cleared',
    code: 'C-03',
    lieu: 'La Prairie',
    extra: const {'method': 'CAG', 'eggs': 5, 'chicks': 4},
    updated: DateTime.parse('2026-06-10T08:00:00Z'),
    history: _history([
      (null, 'suspected', '2026-05-01T08:00:00Z'),
      ('suspected', 'located', '2026-05-03T08:00:00Z'),
      ('located', 'protected', '2026-05-05T08:00:00Z'),
      ('protected', 'fledged', '2026-06-01T08:00:00Z'),
      ('fledged', 'fledged_cleared', '2026-06-08T08:00:00Z'),
    ]),
  );
}

List<Override> _plain() => [fixedClock, _online, _idleSync];

Future<void> _nestShot(Ctx c, {bool dark = false, bool media = false}) async {
  await _prefs(c.db, dark: dark);
  await _seedNests(c.db);
  final app = FeatureApp(c.db, notFound, extra: _plain());
  await c.boot(app, '/nests/D1');
  final position = c.tester.state<ScrollableState>(find.byType(Scrollable).first).position;
  if (media) {
    for (var i = 0; i < 30 && qa(NestsKeys.detailMedia).evaluate().isEmpty; i++) {
      position.jumpTo(math.min(position.maxScrollExtent, position.pixels + 250));
      await c.tester.pump();
    }
    if (qa(NestsKeys.detailMedia).evaluate().isNotEmpty) {
      await Scrollable.ensureVisible(
        c.tester.element(qa(NestsKeys.detailMedia)),
        alignment: 0.1,
      );
    }
  } else {
    position.jumpTo(330);
  }
  await settle(c.tester);
}

Future<void> _register(Ctx c) async {
  await _prefs(c.db);
  final server = CardServer();
  final app = server.app(
    c.db,
    session: const SessionSignedOut(),
    extra: [
      fixedClock,
      _online,
      _idleSync,
      photoSourceProvider.overrideWithValue(StubPhotoSource(fictionalCard())),
    ],
  );
  await c.boot(app, '/register');
  await auth.type(c.tester, AuthKeys.registerPseudonym, 'camille_ex');
  await auth.type(c.tester, AuthKeys.registerDisplayName, 'Camille Exemple');
  await auth.type(c.tester, AuthKeys.registerPassword, 'Busard-Exemple-2026!');
  await auth.press(c.tester, AuthKeys.registerConsent);
  await auth.press(c.tester, AuthKeys.registerRules);
  await auth.press(c.tester, AuthKeys.registerCardGallery);
  await c.tester.ensureVisible(qa(AuthKeys.registerCardPreview));
  await settle(c.tester);
}

Future<void> _pending(Ctx c) async {
  await _prefs(c.db);
  final card = auth.cardJson(state: 'submitted', submittedAt: '2026-06-15T09:12:00.000Z');
  final server = CardServer(status: 'pending', card: card);
  final app = server.app(
    c.db,
    session: SessionSignedIn(pendingUser(card)),
    extra: [fixedClock, _online, _idleSync],
  );
  await c.boot(app, '/pending');
}

Future<void> _security(Ctx c) async {
  await _prefs(c.db);
  final server = FakeServer()
    ..totp = true
    ..remaining = 8
    ..events = [
      {'id': 'e1', 'kind': 'login', 'created_at': '2026-06-15T07:50:00Z'},
      {'id': 'e2', 'kind': 'mfa_enabled', 'created_at': '2026-06-10T18:30:00Z'},
    ];
  final app = FeatureApp(c.db, handlerOf(server), session: server.session(), extra: _plain());
  await c.boot(app, '/settings/security');
}

Future<void> _mine(Ctx c, {bool sun = false}) async {
  await _prefs(c.db, sun: sun);
  await _seedMine(c.db);
  final app = FeatureApp(c.db, notFound, extra: _plain());
  await c.boot(app, '/mine');
}

Future<void> _nestList(Ctx c, {bool sun = false}) async {
  await _prefs(c.db, sun: sun);
  await _seedNests(c.db);
  final app = FeatureApp(c.db, notFound, extra: _plain());
  await c.boot(app, '/nests');
}

Future<void> _stats(Ctx c) async {
  await _prefs(c.db);
  final app = FeatureApp(
    c.db,
    notFound,
    extra: [..._plain(), statsBundleProvider.overrideWith((ref) async => sampleBundle())],
  );
  await c.boot(app, '/stats');
}

final shots = <Shot>[
  Shot('carte', 'La carte des busards, même sans réseau', false, false, (c) => _mapShot(c, dark: false)),
  Shot('legende', 'Filtres, couches et légende', false, false, (c) => _mapShot(c, dark: false, legend: true)),
  Shot('saisie', 'Saisie rapide, avec photos', false, false, _captureShot),
  Shot('observations', 'Vos observations, même hors ligne', false, false, _mine),
  Shot('nid', 'Le suivi de chaque nid, étape par étape', false, false, _nestShot),
  Shot('stats', 'Les statistiques de la saison', false, false, _stats),
  Shot('inscription', 'Inscription par pseudonyme, sans e-mail', false, false, _register),
  Shot('attente', 'Comptes validés par l’association', false, false, _pending),
  Shot('securite', 'Double authentification facultative', false, false, _security),
  Shot('plein-soleil', 'Le mode plein soleil', false, true, (c) => _nestList(c, sun: true)),
  Shot('carte-sombre', 'Un thème sombre pour l’affût', true, false, (c) => _mapShot(c, dark: true)),
  Shot('nid-sombre', 'Photos et vidéos de chaque nid', true, false, (c) => _nestShot(c, dark: true, media: true)),
];

Uint8List _flatPng(ByteData data, int width, int height, int outW, int outH) {
  var image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: data.buffer,
    numChannels: 4,
  );
  if (width != outW || height != outH) {
    image = img.copyCrop(image, x: 0, y: 0, width: outW, height: outH);
  }
  return Uint8List.fromList(img.encodePng(image.convert(numChannels: 3), level: 9));
}

Widget _framed(ui.Image image, String caption, Target t, Color top, Color bottom) {
  final w = t.width.toDouble();
  final h = t.height.toDouble();
  final shotW = w * 0.8;
  final shotH = shotW * h / w;
  return Directionality(
    textDirection: TextDirection.ltr,
    child: SizedBox(
      width: w,
      height: h,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [top, bottom],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: w * 0.08,
              right: w * 0.08,
              top: h * 0.035,
              child: Text(
                caption,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: sbFontFamily,
                  fontWeight: FontWeight.w700,
                  fontSize: w * (t.width > 1500 ? 0.046 : 0.062),
                  height: 1.18,
                  color: const Color(0xFFFFFFFF),
                  decoration: TextDecoration.none,
                ),
              ),
            ),
            Positioned(
              left: (w - shotW) / 2,
              top: h * 0.17,
              width: shotW,
              height: shotH,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF0B1A14),
                  borderRadius: BorderRadius.circular(w * 0.07),
                ),
                child: Padding(
                  padding: EdgeInsets.all(w * 0.012),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(w * 0.058),
                    child: RawImage(image: image, fit: BoxFit.cover),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

void main() {
  final out = Directory(
    Platform.environment['STORE_OUT'] ?? '../store/screenshots',
  );
  final onlyShots = Platform.environment['STORE_SHOTS']?.split(',');
  final onlyTargets = Platform.environment['STORE_TARGETS']?.split(',');

  setUpAll(loadBundledFonts);

  for (final target in targets) {
    if (onlyTargets != null && !onlyTargets.contains(target.name)) continue;
    for (final shot in shots) {
      if (!target.shots!.contains(shot.id)) continue;
      if (onlyShots != null && !onlyShots.contains(shot.id)) continue;
      final index = target.shots!.indexOf(shot.id) + 1;
      final file = '${index.toString().padLeft(2, '0')}-${shot.id}.png';
      testWidgets('${target.name} ${shot.id}', (tester) async {
        final db = memoryDatabase();
        addTearDown(db.close);
        tester.view
          ..physicalSize = Size(target.width.toDouble(), target.height.toDouble())
          ..devicePixelRatio = target.ratio;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        final ctx = Ctx(
          tester,
          db,
          key,
          Size(target.logicalWidth, target.height / target.ratio),
        );
        await shot.run(ctx);
        expect(tester.takeException(), isNull);
        final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
        final image = (await tester.runAsync(
          () => boundary.toImage(pixelRatio: target.ratio),
        ))!;
        final data = (await tester.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        final png = _flatPng(data, image.width, image.height, target.width, target.height);
        final dir = Directory('${out.path}/${target.dir}')..createSync(recursive: true);
        File('${dir.path}/$file').writeAsBytesSync(png);

        if (target.marketing) {
          await tester.pumpWidget(const SizedBox());
          tester.view.devicePixelRatio = 1;
          final mk = GlobalKey();
          await tester.pumpWidget(
            RepaintBoundary(
              key: mk,
              child: _framed(
                image,
                shot.caption,
                target,
                const Color(0xFF1B6B53),
                const Color(0xFF0E3A2D),
              ),
            ),
          );
          await tester.pump();
          final mb = tester.renderObject<RenderRepaintBoundary>(find.byKey(mk));
          final mimg = (await tester.runAsync(
            () => mb.toImage(pixelRatio: 1),
          ))!;
          final mdata = (await tester.runAsync(
            () => mimg.toByteData(format: ui.ImageByteFormat.rawRgba),
          ))!;
          final mdir = Directory('${out.path}/${target.dir}-marketing')
            ..createSync(recursive: true);
          File('${mdir.path}/$file').writeAsBytesSync(
            _flatPng(mdata, mimg.width, mimg.height, target.width, target.height),
          );
          mimg.dispose();
        }
        image.dispose();
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(milliseconds: 10));
      });
    }
  }

  if (onlyShots == null && onlyTargets == null || onlyShots?.contains('feature-graphic') == true) {
    testWidgets('feature graphic', (tester) async {
      tester.view
        ..physicalSize = const Size(1024, 500)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final icon = (await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(
          File('ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png')
              .readAsBytesSync(),
        );
        return (await codec.getNextFrame()).image;
      }))!;
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1B6B53), Color(0xFF0E3A2D)],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 72),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(56),
                      child: SizedBox(
                        width: 240,
                        height: 240,
                        child: RawImage(image: icon, fit: BoxFit.cover),
                      ),
                    ),
                    const SizedBox(width: 56),
                    const Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SauvBusard',
                            style: TextStyle(
                              fontFamily: sbFontFamily,
                              fontWeight: FontWeight.w700,
                              fontSize: 76,
                              color: Color(0xFFFFFFFF),
                              decoration: TextDecoration.none,
                            ),
                          ),
                          SizedBox(height: 14),
                          Text(
                            'Recensez les busards et suivez leurs nids, même sans réseau',
                            style: TextStyle(
                              fontFamily: sbFontFamily,
                              fontWeight: FontWeight.w500,
                              fontSize: 33,
                              height: 1.25,
                              color: Color(0xFFE8F1EC),
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final boundary = tester.renderObject<RenderRepaintBoundary>(find.byKey(key));
      final image = (await tester.runAsync(() => boundary.toImage()))!;
      final data = (await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      ))!;
      final dir = Directory('${out.path}/android')..createSync(recursive: true);
      File('${dir.path}/feature-graphic.png')
          .writeAsBytesSync(_flatPng(data, image.width, image.height, 1024, 500));
    });
  }
}
