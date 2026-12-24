import 'package:drift/drift.dart';

import 'daos.dart';
import 'tables.dart';

part 'database.g.dart';

const sectorsCacheKey = 'sectors';

@DriftDatabase(
  tables: [
    Observations,
    PhotosLocal,
    VideosLocal,
    Nests,
    NestVisits,
    NestChicks,
    FieldDays,
    Outbox,
    SyncState,
    PublicObservationsCache,
    PublicNestsCache,
    StatsCache,
    ReferenceCache,
    Prefs,
  ],
  daos: [ObservationsDao, NestsDao, FieldDaysDao, OutboxDao, KvDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(photosLocal, photosLocal.thumb);
            await m.createTable(videosLocal);
          }
          if (from < 3) {
            await m.createTable(fieldDays);
          }
          if (from < 5) {
            await customStatement('DROP TABLE IF EXISTS feedback_outbox');
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<void> wipeCommunityCache() async {
    await transaction(() async {
      await delete(publicObservationsCache).go();
      await delete(publicNestsCache).go();
      await delete(statsCache).go();
      await (delete(referenceCache)..where((r) => r.key.equals(sectorsCacheKey)))
          .go();
    });
  }

  Future<void> wipeUserData() async {
    await transaction(() async {
      await (delete(referenceCache)..where((r) => r.key.equals(sectorsCacheKey)))
          .go();
      for (final table in <TableInfo<Table, dynamic>>[
        observations,
        photosLocal,
        videosLocal,
        nests,
        nestVisits,
        nestChicks,
        fieldDays,
        outbox,
        syncState,
        publicObservationsCache,
        publicNestsCache,
        statsCache,
      ]) {
        await delete(table).go();
      }
    });
  }
}
