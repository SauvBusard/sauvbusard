import 'package:drift/drift.dart';

import 'daos.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Observations,
    PhotosLocal,
    VideosLocal,
    Nests,
    NestVisits,
    NestChicks,
    Outbox,
    SyncState,
    PublicObservationsCache,
    PublicNestsCache,
    StatsCache,
    ReferenceCache,
    Prefs,
  ],
  daos: [ObservationsDao, NestsDao, OutboxDao, KvDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            await m.addColumn(photosLocal, photosLocal.thumb);
            await m.createTable(videosLocal);
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  Future<void> wipeUserData() async {
    await transaction(() async {
      for (final table in <TableInfo<Table, dynamic>>[
        observations,
        photosLocal,
        videosLocal,
        nests,
        nestVisits,
        nestChicks,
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
