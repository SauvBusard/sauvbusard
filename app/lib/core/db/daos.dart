import 'package:drift/drift.dart';

import 'database.dart';
import 'tables.dart';

part 'daos.g.dart';

enum OutboxEntity {
  nest('nest'),
  observation('observation'),
  nestVisit('nest_visit'),
  nestChick('nest_chick'),
  fieldDay('field_day');

  const OutboxEntity(this.wire);
  final String wire;
}

@DriftAccessor(tables: [Outbox])
class OutboxDao extends DatabaseAccessor<AppDatabase> with _$OutboxDaoMixin {
  OutboxDao(super.db);

  Future<void> enqueue(OutboxEntity entity, String id, DateTime now) {
    return into(outbox).insert(
      OutboxCompanion.insert(
        entity: entity.wire,
        entityId: id,
        queuedAt: now.toUtc(),
      ),
      mode: InsertMode.insertOrIgnore,
    );
  }

  Future<void> remove(OutboxEntity entity, String id) {
    return (delete(
      outbox,
    )..where((o) => o.entity.equals(entity.wire) & o.entityId.equals(id))).go();
  }

  Future<List<OutboxData>> pending() {
    return (select(outbox)..orderBy([(o) => OrderingTerm.asc(o.seq)])).get();
  }

  Stream<int> watchCount() {
    final count = outbox.seq.count();
    return (selectOnly(
      outbox,
    )..addColumns([count])).map((row) => row.read(count) ?? 0).watchSingle();
  }

  Stream<Set<String>> watchPendingIds(OutboxEntity entity) {
    return (select(outbox)..where((o) => o.entity.equals(entity.wire)))
        .watch()
        .map((rows) => {for (final r in rows) r.entityId});
  }

  Future<int> count() async {
    final count = outbox.seq.count();
    final row = await (selectOnly(outbox)..addColumns([count])).getSingle();
    return row.read(count) ?? 0;
  }
}

@DriftAccessor(tables: [Observations, PhotosLocal, VideosLocal, Outbox])
class ObservationsDao extends DatabaseAccessor<AppDatabase>
    with _$ObservationsDaoMixin {
  ObservationsDao(super.db);

  Future<void> saveLocal(
    ObservationsCompanion row, {
    List<PhotosLocalCompanion> newPhotos = const [],
    List<String> removedPhotoIds = const [],
    List<VideosLocalCompanion> newVideos = const [],
    List<String> removedVideoIds = const [],
    required DateTime now,
  }) {
    return transaction(() async {
      await into(observations).insertOnConflictUpdate(row);
      final id = row.id.value;
      for (final photo in newPhotos) {
        await into(photosLocal).insertOnConflictUpdate(photo);
      }
      for (final video in newVideos) {
        await into(videosLocal).insertOnConflictUpdate(video);
      }
      for (final videoId in removedVideoIds) {
        final existing = await (select(
          videosLocal,
        )..where((v) => v.id.equals(videoId))).getSingleOrNull();
        if (existing == null) continue;
        if (existing.readyAt == null) {
          await (delete(videosLocal)..where((v) => v.id.equals(videoId))).go();
        } else {
          await (update(videosLocal)..where((v) => v.id.equals(videoId))).write(
            VideosLocalCompanion(deletedAt: Value(now.toUtc())),
          );
        }
      }
      for (final photoId in removedPhotoIds) {
        final existing = await (select(
          photosLocal,
        )..where((p) => p.id.equals(photoId))).getSingleOrNull();
        if (existing == null) continue;
        if (existing.uploadedAt == null) {
          await (delete(photosLocal)..where((p) => p.id.equals(photoId))).go();
        } else {
          await (update(photosLocal)..where((p) => p.id.equals(photoId))).write(
            PhotosLocalCompanion(deletedAt: Value(now.toUtc())),
          );
        }
      }
      await db.outboxDao.enqueue(OutboxEntity.observation, id, now);
    });
  }

  Future<void> softDelete(String id, DateTime now) {
    return transaction(() async {
      await (update(observations)..where((o) => o.id.equals(id))).write(
        ObservationsCompanion(
          deletedAt: Value(now.toUtc()),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.observation, id, now);
    });
  }

  Future<void> restore(String id, DateTime now) {
    return transaction(() async {
      await (update(observations)..where((o) => o.id.equals(id))).write(
        ObservationsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.observation, id, now);
    });
  }

  Future<void> upsertFromServer(ObservationsCompanion row) {
    return into(observations).insertOnConflictUpdate(row);
  }

  Future<Observation?> byId(String id) {
    return (select(
      observations,
    )..where((o) => o.id.equals(id))).getSingleOrNull();
  }

  Stream<Observation?> watchById(String id) {
    return (select(
      observations,
    )..where((o) => o.id.equals(id))).watchSingleOrNull();
  }

  Stream<List<Observation>> watchLive() {
    return (select(observations)
          ..where((o) => o.deletedAt.isNull())
          ..orderBy([(o) => OrderingTerm.desc(o.observedAt)]))
        .watch();
  }

  Future<List<Observation>> live() {
    return (select(observations)
          ..where((o) => o.deletedAt.isNull())
          ..orderBy([(o) => OrderingTerm.desc(o.observedAt)]))
        .get();
  }

  Stream<List<PhotosLocalData>> watchPhotos(String observationId) {
    return (select(photosLocal)
          ..where(
            (p) => p.observationId.equals(observationId) & p.deletedAt.isNull(),
          )
          ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
        .watch();
  }

  Future<List<PhotosLocalData>> photos(String observationId) {
    return (select(photosLocal)
          ..where(
            (p) => p.observationId.equals(observationId) & p.deletedAt.isNull(),
          )
          ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
        .get();
  }

  Future<List<VideosLocalData>> videos(String observationId) {
    return (select(videosLocal)
          ..where(
            (v) => v.observationId.equals(observationId) & v.deletedAt.isNull(),
          )
          ..orderBy([(v) => OrderingTerm.asc(v.createdAt)]))
        .get();
  }

  Future<void> markPhotoUploaded(String id, DateTime now) {
    return (update(photosLocal)..where((p) => p.id.equals(id))).write(
      PhotosLocalCompanion(
        uploadedAt: Value(now.toUtc()),
        data: const Value(null),
        thumb: const Value(null),
      ),
    );
  }
}

@DriftAccessor(tables: [Nests, NestVisits, NestChicks, PhotosLocal, Outbox])
class NestsDao extends DatabaseAccessor<AppDatabase> with _$NestsDaoMixin {
  NestsDao(super.db);

  Future<void> saveNest(NestsCompanion row, {required DateTime now}) {
    return transaction(() async {
      await into(nests).insertOnConflictUpdate(row);
      await db.outboxDao.enqueue(OutboxEntity.nest, row.id.value, now);
    });
  }

  Future<void> saveVisit(NestVisitsCompanion row, {required DateTime now}) {
    return transaction(() async {
      await into(nestVisits).insertOnConflictUpdate(row);
      await db.outboxDao.enqueue(OutboxEntity.nestVisit, row.id.value, now);
    });
  }

  Future<void> saveChick(NestChicksCompanion row, {required DateTime now}) {
    return transaction(() async {
      await into(nestChicks).insertOnConflictUpdate(row);
      await db.outboxDao.enqueue(OutboxEntity.nestChick, row.id.value, now);
    });
  }

  Future<void> softDeleteNest(String id, DateTime now) {
    return transaction(() async {
      await (update(nests)..where((n) => n.id.equals(id))).write(
        NestsCompanion(
          deletedAt: Value(now.toUtc()),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.nest, id, now);
    });
  }

  Future<void> restoreNest(String id, DateTime now) {
    return transaction(() async {
      await (update(nests)..where((n) => n.id.equals(id))).write(
        NestsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.nest, id, now);
    });
  }

  Future<void> restoreVisit(String id, DateTime now) {
    return transaction(() async {
      await (update(nestVisits)..where((v) => v.id.equals(id))).write(
        NestVisitsCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.nestVisit, id, now);
    });
  }

  Future<void> restoreChick(String id, DateTime now) {
    return transaction(() async {
      await (update(nestChicks)..where((c) => c.id.equals(id))).write(
        NestChicksCompanion(
          deletedAt: const Value(null),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.nestChick, id, now);
    });
  }

  Future<void> softDeleteVisit(String id, DateTime now) {
    return transaction(() async {
      await (update(nestVisits)..where((v) => v.id.equals(id))).write(
        NestVisitsCompanion(
          deletedAt: Value(now.toUtc()),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.nestVisit, id, now);
    });
  }

  Future<void> softDeleteChick(String id, DateTime now) {
    return transaction(() async {
      await (update(nestChicks)..where((c) => c.id.equals(id))).write(
        NestChicksCompanion(
          deletedAt: Value(now.toUtc()),
          updatedAt: Value(now.toUtc()),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.nestChick, id, now);
    });
  }

  Future<Nest?> nestById(String id) {
    return (select(nests)..where((n) => n.id.equals(id))).getSingleOrNull();
  }

  Stream<List<Nest>> watchLiveNests() {
    return (select(nests)
          ..where((n) => n.deletedAt.isNull())
          ..orderBy([(n) => OrderingTerm.desc(n.updatedAt)]))
        .watch();
  }

  Stream<List<NestVisit>> watchVisits(String nestId) {
    return (select(nestVisits)
          ..where((v) => v.nestId.equals(nestId) & v.deletedAt.isNull())
          ..orderBy([(v) => OrderingTerm.desc(v.visitedAt)]))
        .watch();
  }

  Stream<List<NestChick>> watchChicks(String nestId) {
    return (select(nestChicks)
          ..where((c) => c.nestId.equals(nestId) & c.deletedAt.isNull())
          ..orderBy([(c) => OrderingTerm.asc(c.createdAt)]))
        .watch();
  }
}

@DriftAccessor(tables: [FieldDays, Outbox])
class FieldDaysDao extends DatabaseAccessor<AppDatabase>
    with _$FieldDaysDaoMixin {
  FieldDaysDao(super.db);

  Future<DateTime> _nextStamp(String id, DateTime now) async {
    final stored = (await byId(id))?.updatedAt.toUtc();
    final utc = now.toUtc();
    if (stored == null || utc.isAfter(stored)) return utc;
    return stored.add(const Duration(milliseconds: 1));
  }

  Future<void> saveLocal(FieldDaysCompanion row, {required DateTime now}) {
    return transaction(() async {
      final stamp = await _nextStamp(row.id.value, now);
      await into(fieldDays)
          .insertOnConflictUpdate(row.copyWith(updatedAt: Value(stamp)));
      await db.outboxDao.enqueue(OutboxEntity.fieldDay, row.id.value, now);
    });
  }

  Future<void> softDelete(String id, DateTime now) {
    return transaction(() async {
      final stamp = await _nextStamp(id, now);
      await (update(fieldDays)..where((d) => d.id.equals(id))).write(
        FieldDaysCompanion(
          deletedAt: Value(now.toUtc()),
          updatedAt: Value(stamp),
        ),
      );
      await db.outboxDao.enqueue(OutboxEntity.fieldDay, id, now);
    });
  }

  Future<void> upsertFromServer(FieldDaysCompanion row) {
    return into(fieldDays).insertOnConflictUpdate(row);
  }

  Future<FieldDay?> byId(String id) {
    return (select(fieldDays)..where((d) => d.id.equals(id))).getSingleOrNull();
  }

  Future<FieldDay?> liveOnDay(String day, {String? exceptId}) {
    return (select(fieldDays)
          ..where(
            (d) =>
                d.day.equals(day) &
                d.deletedAt.isNull() &
                (exceptId == null
                    ? const Constant(true)
                    : d.id.equals(exceptId).not()),
          )
          ..limit(1))
        .getSingleOrNull();
  }

  Stream<List<FieldDay>> watchLive() {
    return (select(fieldDays)
          ..where((d) => d.deletedAt.isNull())
          ..orderBy([
            (d) => OrderingTerm.desc(d.day),
            (d) => OrderingTerm.desc(d.id),
          ]))
        .watch();
  }

  Stream<FieldDay?> watchById(String id) {
    return (select(
      fieldDays,
    )..where((d) => d.id.equals(id))).watchSingleOrNull();
  }
}

@DriftAccessor(tables: [Prefs, SyncState, ReferenceCache, StatsCache])
class KvDao extends DatabaseAccessor<AppDatabase> with _$KvDaoMixin {
  KvDao(super.db);

  Future<String?> pref(String key) async {
    final row = await (select(
      prefs,
    )..where((p) => p.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Stream<String?> watchPref(String key) {
    return (select(prefs)..where((p) => p.key.equals(key)))
        .watchSingleOrNull()
        .map((row) => row?.value);
  }

  Future<void> setPref(String key, String value) {
    return into(prefs)
        .insertOnConflictUpdate(PrefsCompanion.insert(key: key, value: value));
  }

  Future<void> removePref(String key) {
    return (delete(prefs)..where((p) => p.key.equals(key))).go();
  }

  Future<void> clearPrefs() => delete(prefs).go();

  Future<String?> syncValue(String key) async {
    final row = await (select(
      syncState,
    )..where((s) => s.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setSyncValue(String key, String value) {
    return into(
      syncState,
    ).insertOnConflictUpdate(SyncStateCompanion.insert(key: key, value: value));
  }

  Future<void> removeSyncValue(String key) {
    return (delete(syncState)..where((s) => s.key.equals(key))).go();
  }

  Future<ReferenceCacheData?> referenceCacheEntry(String key) {
    return (select(
      referenceCache,
    )..where((r) => r.key.equals(key))).getSingleOrNull();
  }

  Future<void> putReferenceCache(String key, String json, DateTime now) {
    return into(referenceCache).insertOnConflictUpdate(
      ReferenceCacheCompanion.insert(
        key: key,
        json: json,
        fetchedAt: now.toUtc(),
      ),
    );
  }

  Future<StatsCacheData?> statsCacheEntry(String key) {
    return (select(
      statsCache,
    )..where((r) => r.key.equals(key))).getSingleOrNull();
  }

  Future<void> putStatsCache(String key, String json, DateTime now) {
    return into(statsCache).insertOnConflictUpdate(
      StatsCacheCompanion.insert(key: key, json: json, fetchedAt: now.toUtc()),
    );
  }
}
