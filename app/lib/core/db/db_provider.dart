import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../device/providers.dart';
import 'database.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final config = ref.watch(appConfigProvider);
  final connection = driftDatabase(
    name: 'sauvbusard',
    native: config.fakeDevice
        ? DriftNativeOptions(
            shareAcrossIsolates: false,
            databasePath: () async {
              final dir = await getTemporaryDirectory();
              return '${dir.path}/busard_qa_${const Uuid().v4()}.db';
            },
          )
        : null,
    web: DriftWebOptions(
      sqlite3Wasm: Uri.parse('sqlite3.wasm'),
      driftWorker: Uri.parse('drift_worker.js'),
    ),
  );
  final db = AppDatabase(connection);
  ref.onDispose(db.close);
  return db;
});

final outboxDaoProvider = Provider((ref) => ref.watch(appDatabaseProvider).outboxDao);
final observationsDaoProvider =
    Provider((ref) => ref.watch(appDatabaseProvider).observationsDao);
final nestsDaoProvider = Provider((ref) => ref.watch(appDatabaseProvider).nestsDao);
final kvDaoProvider = Provider((ref) => ref.watch(appDatabaseProvider).kvDao);
final fieldDaysDaoProvider =
    Provider((ref) => ref.watch(appDatabaseProvider).fieldDaysDao);
