import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';

import '../api/api_client.dart';
import '../api/entity_json.dart';
import '../api/models.dart';
import '../api/problem.dart';
import '../db/daos.dart';
import '../db/database.dart';
import '../device/clock.dart';
import 'media_errors.dart';
import 'photo_thumb.dart';
import 'status_history.dart';
import 'sync_engine.dart';
import 'video_upload.dart';

const fieldDayExistsCode = 'field_day_exists';
const outsideTerritoryCode = 'outside_territory';
const pullCursorKey = 'pull_cursor';
const syncBatchSize = 200;
const syncRetryBase = Duration(seconds: 5);
const syncRetryCap = Duration(minutes: 5);

Duration syncRetryDelay(int failures) {
  final seconds = syncRetryBase.inSeconds << (failures - 1).clamp(0, 10);
  final delay = Duration(seconds: seconds);
  return delay > syncRetryCap ? syncRetryCap : delay;
}

void _ignore() {}

void _ignoreProgress(String id, VideoUploadProgress? progress) {}

typedef RetryScheduler = Timer Function(Duration delay, void Function() action);

Timer _defaultScheduler(Duration delay, void Function() action) =>
    Timer(delay, action);

const _entityOrder = [
  OutboxEntity.nest,
  OutboxEntity.observation,
  OutboxEntity.nestVisit,
  OutboxEntity.nestChick,
  OutboxEntity.fieldDay,
];

class _PushItem {
  _PushItem(this.entity, this.id, this.updatedAt, this.json);

  final OutboxEntity entity;
  final String id;
  final DateTime updatedAt;
  final Map<String, dynamic> json;
}

class SyncService implements SyncEngine {
  SyncService({
    required this.api,
    required this.db,
    required this.clock,
    required this.canSync,
    required this.isOnline,
    required this.onPhase,
    required this.onNotice,
    this.scheduleRetry = _defaultScheduler,
    this.onVideoProgress = _ignoreProgress,
    this.onTermsRequired = _ignore,
    this.onDiagnostic,
    this.chunkBytes = videoChunkBytes,
  });

  final ApiClient api;
  final AppDatabase db;
  final Clock clock;
  final bool Function() canSync;
  final Future<bool> Function() isOnline;
  final void Function(SyncPhase phase) onPhase;
  final void Function(SyncNotice notice) onNotice;
  final RetryScheduler scheduleRetry;
  final VideoProgressSink onVideoProgress;
  final void Function() onTermsRequired;
  final void Function(String entry)? onDiagnostic;
  final int chunkBytes;

  Future<void>? _running;
  bool _again = false;
  bool _disposed = false;
  int _failures = 0;
  Timer? _retry;

  int get failures => _failures;

  Future<void> get settled => _running ?? Future<void>.value();

  bool get retryScheduled => _retry?.isActive ?? false;

  void dispose() {
    _disposed = true;
    _retry?.cancel();
  }

  @override
  Future<void> syncNow() {
    _failures = 0;
    return _start();
  }

  Future<void> _start() {
    if (_disposed) return Future.value();
    final running = _running;
    if (running != null) {
      _again = true;
      return running;
    }
    return _running = _loop();
  }

  Future<void> _loop() async {
    try {
      do {
        _again = false;
        await _runOnce();
      } while (_again && !_disposed);
    } finally {
      _running = null;
    }
  }

  Future<void> _runOnce() async {
    await Future<void>.value();
    if (!canSync()) return;
    _retry?.cancel();
    onPhase(SyncPhase.syncing);
    try {
      await _push();
      await _photos();
      await _videos();
      await _pull();
      _failures = 0;
      if (!_disposed) onPhase(SyncPhase.upToDate);
    } on ApiException catch (e) {
      await _fail(e);
    } on DioException catch (e) {
      await _fail(apiExceptionFromDio(e));
    } on Object catch (e) {
      await _fail(ApiException.unexpected(e));
    }
  }

  Future<void> _fail(ApiException error) async {
    if (_disposed) return;
    onDiagnostic?.call(
      'sync fail kind=${error.kind.name} status=${error.status ?? '-'} code=${error.code ?? '-'}${error.kind == ApiFailureKind.unexpected ? ' type=${error.cause.runtimeType}' : ''}',
    );
    if (isTermsRefusal(error)) {
      onPhase(SyncPhase.idle);
      onTermsRequired();
      return;
    }
    if (error.status == 401 || isAccountWait(error)) {
      onPhase(SyncPhase.idle);
      return;
    }
    final offline = error.isNetwork && !await isOnline();
    if (!offline) _failures++;
    onPhase(offline ? SyncPhase.idle : SyncPhase.failed);
    _retry?.cancel();
    _retry = scheduleRetry(syncRetryDelay(_failures < 1 ? 1 : _failures), () {
      _start();
    });
  }

  Future<List<_PushItem>> _collect() async {
    final pending = await db.outboxDao.pending();
    final items = <_PushItem>[];
    for (final entity in _entityOrder) {
      for (final entry in pending.where((o) => o.entity == entity.wire)) {
        final item = await _load(entity, entry.entityId);
        if (item == null) {
          await db.outboxDao.remove(entity, entry.entityId);
        } else {
          items.add(item);
        }
      }
    }
    return items;
  }

  Future<_PushItem?> _load(OutboxEntity entity, String id) async {
    switch (entity) {
      case OutboxEntity.nest:
        final row = await db.nestsDao.nestById(id);
        return row == null
            ? null
            : _PushItem(entity, id, row.updatedAt, nestToPushJson(row));
      case OutboxEntity.observation:
        final row = await db.observationsDao.byId(id);
        return row == null
            ? null
            : _PushItem(entity, id, row.updatedAt, observationToPushJson(row));
      case OutboxEntity.nestVisit:
        final row = await (db.select(
          db.nestVisits,
        )..where((v) => v.id.equals(id))).getSingleOrNull();
        return row == null
            ? null
            : _PushItem(entity, id, row.updatedAt, nestVisitToPushJson(row));
      case OutboxEntity.nestChick:
        final row = await (db.select(
          db.nestChicks,
        )..where((c) => c.id.equals(id))).getSingleOrNull();
        return row == null
            ? null
            : _PushItem(entity, id, row.updatedAt, nestChickToPushJson(row));
      case OutboxEntity.fieldDay:
        final row = await db.fieldDaysDao.byId(id);
        return row == null
            ? null
            : _PushItem(entity, id, row.updatedAt, fieldDayToPushJson(row));
    }
  }

  Future<void> _push() async {
    final items = await _collect();
    for (var start = 0; start < items.length; start += syncBatchSize) {
      final batch = items.skip(start).take(syncBatchSize).toList();
      final body = <String, List<Map<String, dynamic>>>{
        for (final entity in _entityOrder) '${entity.wire}s': [],
      };
      for (final item in batch) {
        body['${item.entity.wire}s']!.add(item.json);
      }
      final response = await api.post(
        '/sync/push',
        (d) => d as Map<String, dynamic>,
        body: body,
      );
      final results = (response['results'] as List<dynamic>? ?? const [])
          .cast<Map<String, dynamic>>();
      final byKey = {for (final i in batch) '${i.entity.wire}:${i.id}': i};
      for (final result in results) {
        final item = byKey['${result['entity']}:${result['id']}'];
        if (item != null) await _applyResult(item, result);
      }
    }
  }

  Future<void> _applyResult(_PushItem item, Map<String, dynamic> result) async {
    final status = result['status'] as String?;
    final record = result['server_record'] as Map<String, dynamic>?;
    final current = await _updatedAt(item.entity, item.id);
    final unchanged = current != null && current == item.updatedAt;
    switch (status) {
      case 'applied':
        if (!unchanged) return;
        if (record != null) await _replaceLocal(item.entity, record);
        await db.outboxDao.remove(item.entity, item.id);
      case 'stale':
        if (!unchanged) return;
        if (record != null) {
          await _replaceLocal(item.entity, record);
          final serverTime = DateTime.tryParse('${record['updated_at']}');
          if (serverTime != null && serverTime.isAfter(item.updatedAt)) {
            onNotice(SyncNotice.conflict);
          }
        }
        await db.outboxDao.remove(item.entity, item.id);
      default:
        final text = _errorText(result['error']);
        onDiagnostic?.call(
          'sync item refused entity=${item.entity.wire} status=$status code=${_errorCode(result['error'])}',
        );
        await _markError(item.entity, item.id, text);
        await db.outboxDao.remove(item.entity, item.id);
    }
  }

  String _errorCode(Object? error) =>
      error is Map<String, dynamic> && error['code'] is String ? error['code'] as String : '-';

  String _errorText(Object? error) {
    if (error is Map<String, dynamic>) {
      if (error['code'] == fieldDayExistsCode) return fieldDayExistsCode;
      if (error['code'] == outsideTerritoryCode) return outsideTerritoryCode;
      final errors = error['errors'];
      if (errors is List && errors.isNotEmpty) {
        return errors
            .map((e) => (e as Map<String, dynamic>)['message'] ?? '')
            .join(', ');
      }
      return (error['detail'] ?? error['title'] ?? error['code'] ?? 'error')
          as String;
    }
    return 'error';
  }

  Future<DateTime?> _updatedAt(OutboxEntity entity, String id) async {
    switch (entity) {
      case OutboxEntity.nest:
        return (await db.nestsDao.nestById(id))?.updatedAt;
      case OutboxEntity.observation:
        return (await db.observationsDao.byId(id))?.updatedAt;
      case OutboxEntity.nestVisit:
        return (await (db.select(
          db.nestVisits,
        )..where((v) => v.id.equals(id))).getSingleOrNull())?.updatedAt;
      case OutboxEntity.nestChick:
        return (await (db.select(
          db.nestChicks,
        )..where((c) => c.id.equals(id))).getSingleOrNull())?.updatedAt;
      case OutboxEntity.fieldDay:
        return (await db.fieldDaysDao.byId(id))?.updatedAt;
    }
  }

  Future<void> _markError(
    OutboxEntity entity,
    String id,
    String message,
  ) async {
    switch (entity) {
      case OutboxEntity.nest:
        await (db.update(db.nests)..where((r) => r.id.equals(id))).write(
          NestsCompanion(syncError: Value(message)),
        );
      case OutboxEntity.observation:
        await (db.update(db.observations)..where((r) => r.id.equals(id))).write(
          ObservationsCompanion(syncError: Value(message)),
        );
      case OutboxEntity.nestVisit:
        await (db.update(db.nestVisits)..where((r) => r.id.equals(id))).write(
          NestVisitsCompanion(syncError: Value(message)),
        );
      case OutboxEntity.nestChick:
        await (db.update(db.nestChicks)..where((r) => r.id.equals(id))).write(
          NestChicksCompanion(syncError: Value(message)),
        );
      case OutboxEntity.fieldDay:
        await (db.update(db.fieldDays)..where((r) => r.id.equals(id))).write(
          FieldDaysCompanion(syncError: Value(message)),
        );
    }
  }

  Future<void> _replaceLocal(
    OutboxEntity entity,
    Map<String, dynamic> record,
  ) async {
    switch (entity) {
      case OutboxEntity.nest:
        final previous = await db.nestsDao.nestById(record['id'] as String);
        final merged = previous == null
            ? record
            : {
                ...record,
                'status_history': mergeStatusHistory(
                  previous.statusHistory,
                  record['status_history'],
                ),
              };
        await db.into(db.nests).insertOnConflictUpdate(nestFromServer(merged));
        await _applyMedia(entity, record);
      case OutboxEntity.observation:
        await db
            .into(db.observations)
            .insertOnConflictUpdate(observationFromServer(record));
        await _applyMedia(entity, record);
      case OutboxEntity.nestVisit:
        await db
            .into(db.nestVisits)
            .insertOnConflictUpdate(nestVisitFromServer(record));
      case OutboxEntity.nestChick:
        await db
            .into(db.nestChicks)
            .insertOnConflictUpdate(nestChickFromServer(record));
      case OutboxEntity.fieldDay:
        await db
            .into(db.fieldDays)
            .insertOnConflictUpdate(fieldDayFromServer(record));
    }
  }

  Future<void> _applyMedia(OutboxEntity entity, Map<String, dynamic> record) {
    final id = record['id'] as String;
    return db.transaction(() async {
      await _applyPhotoList(entity, id, record['photos']);
      await _applyVideoList(entity, id, record['videos']);
    });
  }

  Future<void> _applyPhotoList(
    OutboxEntity entity,
    String parentId,
    Object? photos,
  ) async {
    if (photos is! List) return;
    final isObservation = entity == OutboxEntity.observation;
    final existing =
        await (db.select(db.photosLocal)..where(
              (p) => isObservation
                  ? p.observationId.equals(parentId)
                  : p.nestId.equals(parentId),
            ))
            .get();
    final byId = {for (final p in existing) p.id: p};
    final serverIds = <String>{};
    final now = clock.now().toUtc();
    for (final raw in photos.cast<Map<String, dynamic>>()) {
      final id = raw['id'] as String;
      serverIds.add(id);
      final local = byId[id];
      if (local == null) {
        await db
            .into(db.photosLocal)
            .insert(
              PhotosLocalCompanion.insert(
                id: id,
                observationId: Value(isObservation ? parentId : null),
                nestId: Value(isObservation ? null : parentId),
                width: Value((raw['width'] as num?)?.toInt() ?? 0),
                height: Value((raw['height'] as num?)?.toInt() ?? 0),
                bytes: Value((raw['bytes'] as num?)?.toInt() ?? 0),
                createdAt:
                    DateTime.tryParse('${raw['created_at']}')?.toUtc() ?? now,
                uploadedAt: Value(now),
                urlThumb: Value(raw['url_thumb'] as String?),
                urlFull: Value(raw['url_full'] as String?),
              ),
            );
      } else if (local.uploadedAt == null && local.deletedAt == null) {
        await (db.update(db.photosLocal)..where((p) => p.id.equals(id))).write(
          PhotosLocalCompanion(
            uploadedAt: Value(now),
            urlThumb: Value(raw['url_thumb'] as String?),
            urlFull: Value(raw['url_full'] as String?),
          ),
        );
      }
    }
    for (final local in existing) {
      if (local.uploadedAt != null &&
          local.deletedAt == null &&
          !serverIds.contains(local.id)) {
        await (db.delete(
          db.photosLocal,
        )..where((p) => p.id.equals(local.id))).go();
      }
    }
  }

  Future<void> _applyVideoList(
    OutboxEntity entity,
    String parentId,
    Object? videos,
  ) async {
    if (videos is! List) return;
    final isObservation = entity == OutboxEntity.observation;
    final existing =
        await (db.select(db.videosLocal)..where(
              (v) => isObservation
                  ? v.observationId.equals(parentId)
                  : v.nestId.equals(parentId),
            ))
            .get();
    final byId = {for (final v in existing) v.id: v};
    final serverIds = <String>{};
    final now = clock.now().toUtc();
    for (final raw in videos.cast<Map<String, dynamic>>()) {
      final server = ApiVideo.fromJson(raw);
      serverIds.add(server.id);
      if (!server.isReady) continue;
      final local = byId[server.id];
      final readyAt = (server.readyAt ?? now).toUtc();
      if (local == null) {
        await db
            .into(db.videosLocal)
            .insert(
              VideosLocalCompanion.insert(
                id: server.id,
                observationId: Value(isObservation ? parentId : null),
                nestId: Value(isObservation ? null : parentId),
                bytes: Value(server.bytes),
                durationMs: Value(server.durationMs ?? 0),
                width: Value(server.width ?? 0),
                height: Value(server.height ?? 0),
                receivedBytes: Value(server.bytes),
                createdAt: (server.createdAt ?? now).toUtc(),
                readyAt: Value(readyAt),
                urlPoster: Value(server.urlPoster),
                urlPosterThumb: Value(server.urlPosterThumb),
              ),
            );
      } else if (local.readyAt == null && local.deletedAt == null) {
        await (db.update(
          db.videosLocal,
        )..where((v) => v.id.equals(server.id))).write(
          VideosLocalCompanion(
            readyAt: Value(readyAt),
            path: const Value(null),
            bytes: Value(server.bytes),
            receivedBytes: Value(server.bytes),
            urlPoster: Value(server.urlPoster),
            urlPosterThumb: Value(server.urlPosterThumb),
            syncError: const Value(null),
          ),
        );
        await deleteLocalFile(local.path);
      }
    }
    for (final local in existing) {
      if (local.readyAt != null &&
          local.deletedAt == null &&
          !serverIds.contains(local.id)) {
        await (db.delete(
          db.videosLocal,
        )..where((v) => v.id.equals(local.id))).go();
      }
    }
  }

  Future<bool> _parentReady({
    required String? observationId,
    required String? nestId,
    required Set<String> blocked,
  }) async {
    final parentId = observationId ?? nestId;
    if (parentId == null || blocked.contains(parentId)) return false;
    if (observationId != null) {
      final parent = await db.observationsDao.byId(parentId);
      return parent != null && parent.deletedAt == null;
    }
    final parent = await db.nestsDao.nestById(parentId);
    return parent != null && parent.deletedAt == null;
  }

  Future<void> _photos() async {
    final pending = await db.outboxDao.pending();
    final blocked = {for (final o in pending) o.entityId};
    final uploads =
        await (db.select(db.photosLocal)
              ..where(
                (p) =>
                    p.uploadedAt.isNull() &
                    p.deletedAt.isNull() &
                    p.data.isNotNull(),
              )
              ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
            .get();
    for (final photo in uploads) {
      final ready = await _parentReady(
        observationId: photo.observationId,
        nestId: photo.nestId,
        blocked: blocked,
      );
      if (ready) await _upload(photo, (photo.observationId ?? photo.nestId)!);
    }
    final removals = await (db.select(
      db.photosLocal,
    )..where((p) => p.deletedAt.isNotNull() & p.uploadedAt.isNotNull())).get();
    for (final photo in removals) {
      try {
        await api.deletePhoto(photo.id);
      } on ApiException catch (e) {
        if (isTransientMediaError(e)) rethrow;
      }
      final removed = await (db.delete(
        db.photosLocal,
      )..where((p) => p.id.equals(photo.id) & p.deletedAt.isNotNull())).go();
      if (removed == 0) {
        await restoreUndoneRemoval(api, TrashType.photo, photo.id);
      }
    }
  }

  Future<void> _videos() async {
    final pending = await db.outboxDao.pending();
    final blocked = {for (final o in pending) o.entityId};
    await VideoUploader(
      api: api,
      db: db,
      clock: clock,
      onProgress: onVideoProgress,
      chunkBytes: chunkBytes,
    ).run(
      (video) => _parentReady(
        observationId: video.observationId,
        nestId: video.nestId,
        blocked: blocked,
      ),
    );
  }

  Future<void> _upload(PhotosLocalData photo, String parentId) async {
    final thumb = photo.thumb ?? await thumbnailFor(photo.data!);
    if (thumb == null) {
      await _dropPhoto(photo.id);
      return;
    }
    final form = FormData.fromMap({
      'id': photo.id,
      if (photo.observationId != null) 'observation_id': parentId,
      if (photo.nestId != null) 'nest_id': parentId,
      'file': MultipartFile.fromBytes(
        photo.data!,
        filename: '${photo.id}.jpg',
        contentType: DioMediaType('image', 'jpeg'),
      ),
      'thumb': MultipartFile.fromBytes(
        thumb,
        filename: '${photo.id}_thumb.jpg',
        contentType: DioMediaType('image', 'jpeg'),
      ),
    });
    try {
      final stored = await api.post(
        '/photos',
        (d) => d as Map<String, dynamic>,
        body: form,
      );
      await (db.update(
        db.photosLocal,
      )..where((p) => p.id.equals(photo.id))).write(
        PhotosLocalCompanion(
          uploadedAt: Value(clock.now().toUtc()),
          thumb: const Value(null),
          urlThumb: Value(stored['url_thumb'] as String?),
          urlFull: Value(stored['url_full'] as String?),
        ),
      );
    } on ApiException catch (e) {
      if (isTransientMediaError(e)) rethrow;
      await _dropPhoto(photo.id);
    }
  }

  Future<void> _dropPhoto(String id) async {
    await (db.delete(db.photosLocal)..where((p) => p.id.equals(id))).go();
    onNotice(SyncNotice.photoRefused);
  }

  Future<void> _pull() async {
    var restarted = false;
    var cursor = await db.kvDao.syncValue(pullCursorKey);
    while (true) {
      final Map<String, dynamic> page;
      try {
        page = await api.get(
          '/sync/pull',
          (d) => d as Map<String, dynamic>,
          query: {'cursor': ?cursor, 'limit': 500},
        );
      } on ApiException catch (e) {
        if (e.status == 410 && !restarted) {
          restarted = true;
          cursor = null;
          await db.kvDao.removeSyncValue(pullCursorKey);
          continue;
        }
        rethrow;
      }
      await _applyPage(page);
      final next = page['next_cursor'] as String?;
      if (next != null) {
        cursor = next;
        await db.kvDao.setSyncValue(pullCursorKey, next);
      }
      if (page['has_more'] != true) break;
    }
  }

  Future<void> _applyPage(Map<String, dynamic> page) async {
    final pending = await db.outboxDao.pending();
    final blocked = {for (final o in pending) '${o.entity}:${o.entityId}'};
    Iterable<Map<String, dynamic>> list(String key) =>
        (page[key] as List<dynamic>? ?? const []).cast<Map<String, dynamic>>();
    await db.transaction(() async {
      for (final entity in _entityOrder) {
        for (final record in list('${entity.wire}s')) {
          if (blocked.contains('${entity.wire}:${record['id']}')) continue;
          await _replaceLocal(entity, record);
        }
      }
    });
  }
}
