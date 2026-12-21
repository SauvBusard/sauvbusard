import 'package:drift/drift.dart' hide isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/core/db/database.dart';

final _now = DateTime.utc(2026, 6, 15, 8);

ObservationsCompanion _observation(String id, {int count = 1}) {
  return ObservationsCompanion(
    id: Value(id),
    createdAt: Value(_now),
    updatedAt: Value(_now),
    observedAt: Value(_now),
    lat: const Value(48.68),
    lon: const Value(5.89),
    locationSource: const Value('gps'),
    species: const Value('pygargus'),
    sex: const Value('male'),
    breedingIndex: const Value(5),
    tagStatus: const Value('undefined'),
    melanistic: const Value(false),
    count: Value(count),
    notes: const Value(''),
  );
}

NestsCompanion _nest(String id) {
  return NestsCompanion(
    id: Value(id),
    createdAt: Value(_now),
    updatedAt: Value(_now),
    species: const Value('unknown'),
    seasonYear: const Value(2026),
    sheetType: const Value('NID'),
    nestType: const Value('birth'),
    status: const Value('suspected'),
    lat: const Value(48.68),
    lon: const Value(5.89),
  );
}

void main() {
  late AppDatabase db;

  setUp(() => db = AppDatabase(NativeDatabase.memory()));
  tearDown(() => db.close());

  test('saving an observation queues it once in the outbox', () async {
    await db.observationsDao.saveLocal(_observation('o1'), now: _now);
    await db.observationsDao.saveLocal(
      _observation('o1', count: 3).copyWith(
        updatedAt: Value(_now.add(const Duration(minutes: 1))),
      ),
      now: _now,
    );

    final pending = await db.outboxDao.pending();
    expect(pending, hasLength(1));
    expect(pending.single.entity, 'observation');
    expect(pending.single.entityId, 'o1');
    expect((await db.observationsDao.byId('o1'))!.count, 3);
    expect(await db.outboxDao.count(), 1);
  });

  test('soft delete hides the row and keeps it queued', () async {
    await db.observationsDao.saveLocal(_observation('o1'), now: _now);
    await db.observationsDao.saveLocal(_observation('o2'), now: _now);
    await db.outboxDao.remove(OutboxEntity.observation, 'o1');

    await db.observationsDao.softDelete('o1', _now);

    final live = await db.observationsDao.live();
    expect(live.map((o) => o.id), ['o2']);
    final deleted = await db.observationsDao.byId('o1');
    expect(deleted!.deletedAt, isNotNull);
    final pending = await db.outboxDao.pending();
    expect(pending.map((e) => e.entityId), contains('o1'));
  });

  test('outbox count stream follows enqueue and removal', () async {
    final counts = <int>[];
    final sub = db.outboxDao.watchCount().listen(counts.add);
    await pumpEventQueue();
    await db.observationsDao.saveLocal(_observation('o1'), now: _now);
    await pumpEventQueue();
    await db.outboxDao.remove(OutboxEntity.observation, 'o1');
    await pumpEventQueue();
    await sub.cancel();

    expect(counts, containsAllInOrder([0, 1, 0]));
  });

  test('removed photos are deleted when never uploaded, flagged otherwise',
      () async {
    PhotosLocalCompanion photo(String id, {bool uploaded = false}) {
      return PhotosLocalCompanion.insert(
        id: id,
        observationId: const Value('o1'),
        createdAt: _now,
        uploadedAt: Value(uploaded ? _now : null),
      );
    }

    await db.observationsDao.saveLocal(
      _observation('o1'),
      newPhotos: [photo('p1'), photo('p2', uploaded: true)],
      now: _now,
    );
    await db.observationsDao.saveLocal(
      _observation('o1'),
      removedPhotoIds: ['p1', 'p2'],
      now: _now,
    );

    final remaining = await db.select(db.photosLocal).get();
    expect(remaining.map((p) => p.id), ['p2']);
    expect(remaining.single.deletedAt, isNotNull);
    expect(await db.observationsDao.photos('o1'), isEmpty);
  });

  test('nest entities enqueue under their own entity names', () async {
    await db.nestsDao.saveNest(_nest('n1'), now: _now);
    await db.nestsDao.saveVisit(
      NestVisitsCompanion(
        id: const Value('v1'),
        nestId: const Value('n1'),
        createdAt: Value(_now),
        updatedAt: Value(_now),
        visitedAt: Value(_now),
      ),
      now: _now,
    );
    await db.nestsDao.saveChick(
      NestChicksCompanion(
        id: const Value('c1'),
        nestId: const Value('n1'),
        createdAt: Value(_now),
        updatedAt: Value(_now),
        sex: const Value('?'),
      ),
      now: _now,
    );

    final entities = (await db.outboxDao.pending()).map((e) => e.entity);
    expect(entities, ['nest', 'nest_visit', 'nest_chick']);
  });

  test('preferences and caches round trip', () async {
    await db.kvDao.setPref('remember_last', 'false');
    expect(await db.kvDao.pref('remember_last'), 'false');
    await db.kvDao.putReferenceCache('reference', '{"a":1}', _now);
    final cached = await db.kvDao.referenceCacheEntry('reference');
    expect(cached!.json, '{"a":1}');
    expect(cached.fetchedAt.toUtc(), _now);
  });

  test('wiping user data empties synced tables but keeps preferences', () async {
    await db.observationsDao.saveLocal(_observation('o1'), now: _now);
    await db.kvDao.setPref('theme_mode', 'dark');

    await db.wipeUserData();

    expect(await db.observationsDao.live(), isEmpty);
    expect(await db.outboxDao.count(), 0);
    expect(await db.kvDao.pref('theme_mode'), 'dark');
  });
}
