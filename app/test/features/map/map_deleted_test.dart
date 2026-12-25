import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/map/map_models.dart';
import 'package:sauvbusard/features/map/map_providers.dart';

import '../../support/test_app.dart';
import 'map_golden_support.dart' show FixedRemote;
import 'map_test_support.dart' show observationJson;

void main() {
  test('an entry deleted on the device leaves the map at once, despite the remote cache', () async {
    const id = '018f9999-0000-7000-8000-0000000000a1';
    final now = DateTime.utc(2026, 6, 15, 8);
    final db = memoryDatabase();
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(db),
        remoteMapProvider.overrideWith(
          () => FixedRemote(
            MapData(
              observations: [
                MapObservation.fromJson(
                  observationJson(id, lat: 48.7, lon: 5.9),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    final sub = container.listen(mapDataProvider, (_, _) {});
    addTearDown(sub.close);

    await db.observationsDao.saveLocal(
      ObservationsCompanion.insert(
        id: id,
        createdAt: now,
        updatedAt: now,
        observedAt: now,
        lat: 48.7,
        lon: 5.9,
        locationSource: 'gps',
        species: 'pygargus',
        sex: 'male',
        breedingIndex: 1,
        tagStatus: 'undefined',
        melanistic: false,
        count: 1,
        notes: '',
        authorId: Value(testUser.id),
      ),
      now: now,
    );
    await container.read(remoteMapProvider.future);
    await pumpEventQueue();
    expect(container.read(mapDataProvider).observations.map((o) => o.id), [id]);

    await db.observationsDao.softDelete(id, now);
    await pumpEventQueue();
    expect(container.read(mapDataProvider).observations, isEmpty);
  });
}
