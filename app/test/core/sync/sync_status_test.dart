import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';

import '../../support/test_app.dart';

void main() {
  test('pending count includes unsent photos and drops once uploaded', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        syncAutoStartProvider.overrideWithValue(false),
      ],
    );
    addTearDown(container.dispose);
    final counts = <int>[];
    container.listen(syncStatusProvider, (_, n) {
      if (n.hasValue) counts.add(n.value!);
    }, fireImmediately: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    await db.into(db.photosLocal).insert(
          PhotosLocalCompanion.insert(
            id: 'p1',
            observationId: const Value('o1'),
            createdAt: DateTime.utc(2026, 6, 15),
          ),
        );
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(counts.last, 1);
    await (db.update(db.photosLocal)..where((p) => p.id.equals('p1')))
        .write(PhotosLocalCompanion(uploadedAt: Value(DateTime.utc(2026, 6, 15))));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(counts.last, 0);
  });
}
