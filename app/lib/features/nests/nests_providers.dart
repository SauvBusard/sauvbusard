import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/entity_json.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/daos.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/image_intake.dart';
import '../../core/device/photo_failure.dart';
import '../../core/device/photo_pipeline.dart';
import '../../core/device/providers.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/sync/media_repository.dart';
import '../../core/sync/sync_engine.dart';
import 'nest_lifecycle.dart';
import 'nest_rules.dart';
import 'nest_record.dart';

final localNestsProvider = StreamProvider<List<Nest>>(
  (ref) => ref.watch(nestsDaoProvider).watchLiveNests(),
);

final pendingNestIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(outboxDaoProvider).watchPendingIds(OutboxEntity.nest),
);

class NestFilterNotifier extends Notifier<NestFilter> {
  @override
  NestFilter build() => NestFilter.active;

  void select(NestFilter filter) => state = filter;
}

final nestFilterProvider = NotifierProvider<NestFilterNotifier, NestFilter>(
  NestFilterNotifier.new,
);

class NestSearchNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

final nestSearchProvider = NotifierProvider<NestSearchNotifier, String>(
  NestSearchNotifier.new,
);

class NestSeasonNotifier extends Notifier<int?> {
  @override
  int? build() => null;

  void select(int? season) => state = season;
}

final nestSeasonProvider = NotifierProvider<NestSeasonNotifier, int?>(
  NestSeasonNotifier.new,
);

final lastVisitsProvider = StreamProvider<Map<String, DateTime>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.nestVisits)..where((v) => v.deletedAt.isNull()))
      .watch()
      .map((rows) {
    final out = <String, DateTime>{};
    for (final v in rows) {
      final known = out[v.nestId];
      if (known == null || v.visitedAt.isAfter(known)) out[v.nestId] = v.visitedAt;
    }
    return out;
  });
});

@immutable
class NestListEntry {
  const NestListEntry({
    required this.nest,
    required this.history,
    required this.since,
    required this.lastVisit,
    required this.todo,
    required this.pending,
  });

  final Nest nest;
  final List<StatusEvent> history;
  final DateTime? since;
  final DateTime? lastVisit;
  final bool todo;
  final bool pending;
}

List<NestListEntry> buildNestEntries({
  required List<Nest> nests,
  required Map<String, DateTime> lastVisits,
  required Set<String> pending,
  required DateTime now,
}) {
  final entries = [
    for (final n in nests)
      () {
        final history = parseHistory(n.statusHistory);
        final since = statusSince(history, n.status) ?? n.createdAt;
        final last = lastVisits[n.id];
        return NestListEntry(
          nest: n,
          history: history,
          since: since,
          lastVisit: last,
          todo: needsAction(
            status: n.status,
            now: now,
            lastVisit: last,
            since: since,
          ),
          pending: pending.contains(n.id),
        );
      }(),
  ];
  entries.sort((a, b) {
    if (a.todo != b.todo) return a.todo ? -1 : 1;
    return b.nest.updatedAt.compareTo(a.nest.updatedAt);
  });
  return entries;
}

Future<String?> _previewNationalCode(AppDatabase db, Nest n) async {
  final insee = n.communeInsee;
  final national = codes.speciesNationalCode[n.species];
  if (insee == null || insee.isEmpty || national == null) return null;
  final peers = await (db.select(db.nests)
        ..where(
          (r) =>
              r.seasonYear.equals(n.seasonYear) &
              r.species.equals(n.species) &
              r.communeInsee.equals(insee) &
              r.deletedAt.isNull(),
        )
        ..orderBy([
          (r) => OrderingTerm.asc(r.createdAt),
          (r) => OrderingTerm.asc(r.id),
        ]))
      .get();
  final rank = peers.indexWhere((r) => r.id == n.id);
  final letter = String.fromCharCode(65 + (rank < 0 ? 0 : rank).clamp(0, 25));
  final year = seasonYearSuffix(n.seasonYear);
  return '$year$national$insee$letter';
}

Future<NestDetailData?> _loadLocal(AppDatabase db, String id) async {
  final nest = await db.nestsDao.nestById(id);
  if (nest == null || nest.deletedAt != null) return null;
  final visits = await (db.select(db.nestVisits)
        ..where((v) => v.nestId.equals(id) & v.deletedAt.isNull())
        ..orderBy([(v) => OrderingTerm.desc(v.visitedAt)]))
      .get();
  final chicks = await (db.select(db.nestChicks)
        ..where((c) => c.nestId.equals(id) & c.deletedAt.isNull())
        ..orderBy([(c) => OrderingTerm.asc(c.createdAt)]))
      .get();
  return NestDetailData(
    nest: NestRecord.fromRow(
      nest,
      nationalCode: nest.nationalCode == null
          ? await _previewNationalCode(db, nest)
          : null,
    ),
    visits: [for (final v in visits) VisitView.fromRow(v)],
    chicks: [for (final c in chicks) ChickView.fromRow(c)],
    history: parseHistory(nest.statusHistory),
    local: true,
    syncError: nest.syncError,
  );
}

Map<String, dynamic> _jsonMap(dynamic data) =>
    (data is String ? jsonDecode(data) : data) as Map<String, dynamic>;

Future<NestDetailData?> _loadRemote(Ref ref, String id) async {
  final db = ref.read(appDatabaseProvider);
  try {
    final json = await ref.read(apiClientProvider).get('/nests/$id', _jsonMap);
    return NestDetailData(
      nest: NestRecord(json),
      visits: [
        for (final v in (json['visits'] as List<dynamic>? ?? const []))
          VisitView.fromJson(v as Map<String, dynamic>),
      ],
      chicks: [
        for (final c in (json['chicks'] as List<dynamic>? ?? const []))
          ChickView.fromJson(c as Map<String, dynamic>),
      ],
      history: parseHistory(json['status_history']),
      local: false,
    );
  } on ApiException catch (e) {
    if (e.status == 404) return null;
    final cached = await (db.select(db.publicNestsCache)
          ..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    if (cached == null) return null;
    return NestDetailData(
      nest: NestRecord(jsonDecode(cached.json) as Map<String, dynamic>),
      visits: const [],
      chicks: const [],
      history: const [],
      local: false,
    );
  }
}

final nestDetailProvider = StreamProvider.autoDispose
    .family<NestDetailData?, String>((ref, id) async* {
  final db = ref.watch(appDatabaseProvider);
  final changes = db.customSelect(
    'SELECT 1',
    readsFrom: {db.nests, db.nestVisits, db.nestChicks},
  ).watch();
  NestDetailData? remote;
  var remoteTried = false;
  await for (final _ in changes) {
    final local = await _loadLocal(db, id);
    if (local != null) {
      yield local;
      continue;
    }
    if (!ref.mounted) return;
    if (!remoteTried) {
      remoteTried = true;
      remote = await _loadRemote(ref, id);
    }
    yield remote;
  }
});

@immutable
class NestPhotoView {
  const NestPhotoView({
    required this.id,
    this.bytes,
    this.urlThumb,
    this.urlFull,
    this.authorId,
    this.underReview = false,
    this.pendingUpload = false,
  });

  final String id;
  final Uint8List? bytes;
  final String? urlThumb;
  final String? urlFull;
  final String? authorId;
  final bool underReview;
  final bool pendingUpload;
}

@immutable
class NestVideoView {
  const NestVideoView({
    required this.id,
    this.urlPosterThumb,
    this.durationMs,
    this.sent = true,
    this.authorId,
    this.underReview = false,
    this.posterBytes,
    this.syncError,
  });

  factory NestVideoView.fromJson(Map<String, dynamic> json) => NestVideoView(
        id: json['id'] as String,
        urlPosterThumb: json['url_poster_thumb'] as String?,
        durationMs: (json['duration_ms'] as num?)?.toInt(),
        sent: json['status'] != 'uploading',
        authorId: json['author_id'] as String?,
        underReview: json['under_review'] as bool? ?? false,
      );

  final String id;
  final String? urlPosterThumb;
  final int? durationMs;
  final bool sent;
  final String? authorId;
  final bool underReview;
  final Uint8List? posterBytes;
  final String? syncError;
}

@immutable
class NestMedia {
  const NestMedia({this.photos = const [], this.videos = const []});

  final List<NestPhotoView> photos;
  final List<NestVideoView> videos;
}

final nestMediaProvider = StreamProvider.autoDispose
    .family<NestMedia, String>((ref, id) {
  final repo = ref.watch(mediaRepositoryProvider);
  final controller = StreamController<NestMedia>();
  var photos = const <PhotosLocalData>[];
  var videos = const <VideosLocalData>[];
  var gotPhotos = false;
  var gotVideos = false;
  Map<String, dynamic>? remote;

  NestMedia merge() {
    final knownPhotos = {for (final p in photos) p.id};
    final knownVideos = {for (final v in videos) v.id};
    return NestMedia(
      photos: [
        for (final p in photos)
          if (p.deletedAt == null)
            NestPhotoView(
              id: p.id,
              bytes: p.data == null ? null : Uint8List.fromList(p.data!),
              urlThumb: p.urlThumb,
              urlFull: p.urlFull,
              pendingUpload: p.uploadedAt == null,
            ),
        for (final raw in (remote?['photos'] as List<dynamic>? ?? const []))
          if (!knownPhotos.contains((raw as Map<String, dynamic>)['id']))
            NestPhotoView(
              id: raw['id'] as String,
              urlThumb: raw['url_thumb'] as String?,
              urlFull: raw['url_full'] as String?,
              authorId: raw['author_id'] as String?,
              underReview: raw['under_review'] as bool? ?? false,
            ),
      ],
      videos: [
        for (final v in videos)
          if (v.deletedAt == null)
            NestVideoView(
              id: v.id,
              urlPosterThumb: v.urlPosterThumb,
              durationMs: v.durationMs,
              sent: v.readyAt != null,
              posterBytes: v.posterThumb ?? v.poster,
              syncError: v.syncError,
            ),
        for (final raw in (remote?['videos'] as List<dynamic>? ?? const []))
          if (!knownVideos.contains((raw as Map<String, dynamic>)['id']))
            NestVideoView.fromJson(raw),
      ],
    );
  }

  void emit() {
    if (gotPhotos && gotVideos && !controller.isClosed) controller.add(merge());
  }

  final subs = [
    repo.watchPhotos(nestId: id, includeDeleted: true).listen((rows) {
      photos = rows;
      gotPhotos = true;
      emit();
    }),
    repo.watchVideos(nestId: id, includeDeleted: true).listen((rows) {
      videos = rows;
      gotVideos = true;
      emit();
    }),
  ];
  ref.onDispose(() {
    for (final s in subs) {
      s.cancel();
    }
    controller.close();
  });
  ref.read(apiClientProvider).get('/nests/$id', _jsonMap).then((json) {
    remote = json;
    emit();
  }, onError: (Object _) {});
  return controller.stream;
});

final nestPhotoBytesProvider =
    FutureProvider.autoDispose.family<Uint8List, String>((ref, url) async {
  final dio = ref.watch(dioProvider);
  final origin = ref.watch(appConfigProvider).origin;
  final response = await dio.get<List<int>>(
    url.startsWith('http') ? url : '$origin$url',
    options: Options(responseType: ResponseType.bytes),
  );
  if (response.statusCode != 200 || response.data == null) {
    throw StateError('photo unavailable');
  }
  return Uint8List.fromList(response.data!);
});

class NestActions {
  NestActions(this._ref);

  final Ref _ref;

  AppDatabase get _db => _ref.read(appDatabaseProvider);
  DateTime get _now => _ref.read(clockProvider).now().toUtc();

  Future<void> ensureLocal(NestDetailData data) async {
    if (data.local) return;
    final id = data.nest.id;
    final remote = await _loadRemote(_ref, id);
    final source = remote ?? data;
    await _db.transaction(() async {
      await _db
          .into(_db.nests)
          .insertOnConflictUpdate(nestFromServer(source.nest.json));
      final json = source.nest.json;
      for (final v in (json['visits'] as List<dynamic>? ?? const [])) {
        await _db
            .into(_db.nestVisits)
            .insertOnConflictUpdate(
              nestVisitFromServer(v as Map<String, dynamic>),
            );
      }
      for (final c in (json['chicks'] as List<dynamic>? ?? const [])) {
        await _db
            .into(_db.nestChicks)
            .insertOnConflictUpdate(
              nestChickFromServer(c as Map<String, dynamic>),
            );
      }
      if (json['status_history'] != null) {
        await (_db.update(_db.nests)..where((n) => n.id.equals(id))).write(
          NestsCompanion(
            statusHistory: Value(jsonEncode(json['status_history'])),
          ),
        );
      }
    });
  }

  Future<Nest?> transition(
    NestDetailData data,
    String target, {
    String? note,
    DateTime? at,
  }) async {
    await ensureLocal(data);
    final row = await _db.nestsDao.nestById(data.nest.id);
    if (row == null) return null;
    final now = _now;
    final changedAt = at == null || at.isAfter(now) ? now : at.toUtc();
    final me = _ref.read(currentUserProvider);
    final history = (jsonDecode(row.statusHistory) as List<dynamic>)
      ..add(
        jsonDecode(
          encodeEvent(
            id: const Uuid().v7(),
            from: row.status,
            to: target,
            at: changedAt,
            actor: me?.pseudonym,
            note: note,
          ),
        ),
      );
    final failure = target == 'failed' || target == 'failed_protected';
    final cause = note?.trim();
    await _db.nestsDao.saveNest(
      row.toCompanion(true).copyWith(
            status: Value(target),
            updatedAt: Value(now),
            statusHistory: Value(jsonEncode(history)),
            failureCause: failure && cause != null && cause.isNotEmpty
                ? Value(cause)
                : null,
            syncError: const Value(null),
          ),
      now: now,
    );
    return row;
  }

  Future<bool> undoTransition(Nest previous, {required bool authority}) async {
    final pending = await _db.outboxDao
        .watchPendingIds(OutboxEntity.nest)
        .first;
    if (!authority && !pending.contains(previous.id)) return false;
    final now = _now;
    await _db.nestsDao.saveNest(
      previous.toCompanion(true).copyWith(
            updatedAt: Value(now),
            syncError: const Value(null),
          ),
      now: now,
    );
    return true;
  }

  Future<void> deleteNest(String id) =>
      _db.nestsDao.softDeleteNest(id, _now);

  Future<void> restoreNest(String id) =>
      _db.nestsDao.restoreNest(id, _now);

  Future<void> restoreVisit(String id) =>
      _db.nestsDao.restoreVisit(id, _now);

  Future<void> restoreChick(String id) =>
      _db.nestsDao.restoreChick(id, _now);

  Future<bool> addPhoto(String nestId, PhotoOrigin origin) async {
    final picked = await _ref.read(photoSourceProvider).pick(origin);
    if (picked == null) return false;
    final ProcessedPhoto processed;
    try {
      processed = await photoStage(
        PhotoStage.decode,
        () => compressForUpload(picked.bytes),
      );
    } on PhotoStageError catch (stageError) {
      final e = stageError.cause;
      if (e is! FormatException) rethrow;
      final format = sniffImageFormat(picked.bytes);
      throw PhotoStageError(
        PhotoStage.decode,
        ImageIntakeException(
          format == 'heic' || format == 'avif'
              ? ImageIntakeReason.unsupportedFormat
              : ImageIntakeReason.unreadable,
          format: format,
          detail: scrubDiagnostic(e.message),
          origin: origin,
        ),
      );
    }
    await photoStage(
      PhotoStage.save,
      () => _db.into(_db.photosLocal).insert(
            PhotosLocalCompanion.insert(
              id: const Uuid().v7(),
              nestId: Value(nestId),
              data: Value(processed.bytes),
              width: Value(processed.width),
              height: Value(processed.height),
              bytes: Value(processed.bytes.length),
              createdAt: _now,
            ),
          ),
    );
    unawaited(_ref.read(syncEngineProvider).syncNow());
    return true;
  }

  Future<void> deletePhoto(NestPhotoView photo, String nestId) async {
    final now = _now;
    final existing = await (_db.select(_db.photosLocal)
          ..where((p) => p.id.equals(photo.id)))
        .getSingleOrNull();
    if (existing == null) {
      await _db.into(_db.photosLocal).insert(
            PhotosLocalCompanion.insert(
              id: photo.id,
              nestId: Value(nestId),
              createdAt: now,
              uploadedAt: Value(now),
              deletedAt: Value(now),
              urlThumb: Value(photo.urlThumb),
              urlFull: Value(photo.urlFull),
            ),
          );
    } else if (existing.uploadedAt == null) {
      await (_db.delete(_db.photosLocal)..where((p) => p.id.equals(photo.id)))
          .go();
      return;
    } else {
      await (_db.update(_db.photosLocal)..where((p) => p.id.equals(photo.id)))
          .write(PhotosLocalCompanion(deletedAt: Value(now)));
    }
    unawaited(_ref.read(syncEngineProvider).syncNow());
  }

  Future<bool> restorePhoto(NestPhotoView photo, String nestId) =>
      _ref.read(mediaRepositoryProvider).restorePhoto(
            photo.id,
            ifAbsent: PhotosLocalCompanion.insert(
              id: photo.id,
              nestId: Value(nestId),
              createdAt: _now,
              uploadedAt: Value(_now),
              urlThumb: Value(photo.urlThumb),
              urlFull: Value(photo.urlFull),
            ),
          );

  Future<void> deleteVideo(String id) =>
      _ref.read(mediaRepositoryProvider).deleteVideo(id);

  Future<bool> restoreVideo(NestVideoView video, String nestId) =>
      _ref.read(mediaRepositoryProvider).restoreVideo(
            video.id,
            ifAbsent: VideosLocalCompanion.insert(
              id: video.id,
              nestId: Value(nestId),
              createdAt: _now,
              readyAt: Value(_now),
              durationMs: Value(video.durationMs ?? 0),
              urlPosterThumb: Value(video.urlPosterThumb),
            ),
          );

  Future<void> deleteVisit(String id) => _db.nestsDao.softDeleteVisit(id, _now);

  Future<void> deleteChick(String id) => _db.nestsDao.softDeleteChick(id, _now);
}

final nestActionsProvider = Provider<NestActions>(NestActions.new);
