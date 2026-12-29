import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' show Value;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:image/image.dart' as img;
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/observations/observation_detail_controller.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';

const meId = '018f0000-0000-7000-8000-000000000001';
const brunoId = '018f2222-0000-7000-8000-0000000000aa';

Uint8List fieldPhoto(int seed) {
  final image = img.Image(width: 640, height: 400);
  for (final p in image) {
    final t = p.y / 400;
    final horizon = 0.58 + seed * 0.04;
    if (t < horizon) {
      final k = t / horizon;
      p
        ..r = (150 + 60 * k).round()
        ..g = (190 + 40 * k).round()
        ..b = (235 - 20 * k).round();
    } else {
      final k = (t - horizon) / (1 - horizon);
      final stripe = ((p.x + seed * 40) ~/ 24) % 2 == 0 ? 0 : 12;
      p
        ..r = (140 - 60 * k + stripe).round()
        ..g = (160 - 40 * k + stripe).round()
        ..b = (60 - 20 * k).round();
    }
    p.a = 255;
  }
  return Uint8List.fromList(img.encodePng(image));
}

ObservationsCompanion observationRow(
  String id, {
  String species = 'pygargus',
  String sex = 'male',
  int count = 1,
  int breeding = 1,
  DateTime? at,
  String? error,
  String? wingTag,
  String notes = '',
  String authorId = meId,
  String pseudonym = 'obs_alice',
  String tagStatus = 'undefined',
  double? accuracy,
  bool melanistic = false,
}) {
  final when = at ?? DateTime.utc(2026, 6, 15, 8);
  return ObservationsCompanion(
    id: Value(id),
    authorId: Value(authorId),
    authorPseudonym: Value(pseudonym),
    createdAt: Value(when),
    updatedAt: Value(when),
    observedAt: Value(when),
    lat: const Value(48.68),
    lon: const Value(5.89),
    locationSource: const Value('gps'),
    gpsAccuracyM: Value(accuracy),
    species: Value(species),
    sex: Value(sex),
    breedingIndex: Value(breeding),
    tagStatus: Value(tagStatus),
    wingTagCode: Value(wingTag),
    melanistic: Value(melanistic),
    count: Value(count),
    notes: Value(notes),
    syncError: Value(error),
  );
}

Map<String, Object?> remoteObservation(
  String id, {
  String precision = 'exact',
  int breeding = 1,
  String notes = 'Chasse au-dessus du colza',
  int votesUp = 2,
  int votesDown = 2,
  double score = 0.15,
  int? myVote,
  bool authorHidden = false,
  bool underReview = false,
  List<Map<String, Object?>> photos = const [],
  List<Map<String, Object?>> videos = const [],
  String? wingTag,
  String? ring,
  String? authorId = brunoId,
  String? pseudonym = 'obs_bruno',
  List<String> duplicates = const [],
}) {
  return {
    'id': id,
    'author_id': authorHidden ? null : authorId,
    'author_pseudonym': authorHidden ? null : pseudonym,
    'author_hidden': authorHidden,
    'under_review': underReview,
    'created_at': '2026-06-10T08:00:00Z',
    'updated_at': '2026-06-10T08:00:00Z',
    'deleted_at': null,
    'observed_at': '2026-06-15T08:00:00Z',
    'lat': 48.68,
    'lon': 5.89,
    'location_source': 'gps',
    'gps_accuracy_m': 8,
    'species': 'pygargus',
    'sex': 'male',
    'breeding_index': breeding,
    'tag_status': wingTag == null ? 'undefined' : 'read',
    'wing_tag_code': wingTag,
    'ring_number': ring,
    'melanistic': false,
    'count': 3,
    'notes': authorHidden ? '' : notes,
    'location_precision': precision,
    'sensitive': breeding >= 3,
    'photos': authorHidden ? <Object?>[] : photos,
    'videos': authorHidden ? <Object?>[] : videos,
    'votes_up': votesUp,
    'votes_down': votesDown,
    'score': score,
    'my_vote': myVote,
    'possible_duplicate_ids': duplicates,
  };
}

Map<String, Object?> remotePhoto(String id, {bool underReview = false}) => {
  'id': id,
  'url_thumb': '/api/v1/photos/$id?size=thumb',
  'url_full': '/api/v1/photos/$id',
  'under_review': underReview,
};

Map<String, Object?> remoteVideo(
  String id, {
  int durationMs = 12000,
  bool underReview = false,
}) => {
  'id': id,
  'status': 'ready',
  'duration_ms': durationMs,
  'url_poster_thumb': '/api/v1/videos/$id/poster?size=thumb',
  'url_poster': '/api/v1/videos/$id/poster',
  'content_url': '/api/v1/videos/$id/content?sig=x',
  'under_review': underReview,
};

class ObsScenario {
  const ObsScenario({
    this.handler,
    this.online = true,
    this.pending = 0,
    this.refused = 0,
    this.extra = const [],
  });

  final FakeHandler? handler;
  final bool online;
  final int pending;
  final int refused;
  final List<Override> extra;
}

Widget obsApp(
  SbMode mode,
  double scale,
  Widget screen,
  String? location, {
  required AppDatabase db,
  ObsScenario scenario = const ObsScenario(),
}) {
  LocaleSettings.setLocale(AppLocale.fr);
  final handler =
      scenario.handler ??
      (RequestOptions o) async =>
          (status: 404, body: {'status': 404, 'code': 'not_found', 'title': 'x'});
  final dio = buildDio('http://test/api/v1')
    ..httpClientAdapter = FakeAdapter(handler);
  final photos = [fieldPhoto(0), fieldPhoto(1), fieldPhoto(2)];
  return TranslationProvider(
    child: ProviderScope(
      overrides: [
        ...testOverrides(db),
        dioProvider.overrideWithValue(dio),
        photoBytesProvider.overrideWith(
          (ref, url) async => photos[url.codeUnits.fold<int>(0, (a, b) => a + b) % photos.length],
        ),
        onlineProvider.overrideWith((ref) => Stream.value(scenario.online)),
        syncStatusProvider.overrideWith((ref) => Stream.value(scenario.pending)),
        syncRefusedProvider.overrideWith((ref) => Stream.value(scenario.refused)),
        ...scenario.extra,
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeFor(mode),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            size: const Size(412, 892),
            textScaler: TextScaler.linear(scale),
          ),
          child: child!,
        ),
        home: location == null
            ? screen
            : AppShell(location: location, child: screen),
      ),
    ),
  );
}
