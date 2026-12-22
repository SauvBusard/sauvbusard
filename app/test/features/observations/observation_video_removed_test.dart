import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/features/observations/observation_detail_controller.dart';

import '../../support/media_server.dart';
import '../../support/test_app.dart';
import 'obs_test_support.dart';

const _obsId = '018f4444-0000-7000-8000-000000000021';
const _videoId = '018f4444-0000-7000-8000-000000000022';

class _NoSync implements SyncEngine {
  @override
  Future<void> syncNow() async {}
}

void main() {
  test('a video removed by editing disappears from the detail even though the server copy was fetched earlier', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final now = DateTime.utc(2026, 6, 15, 8);
    await db.into(db.observations).insert(observationRow(_obsId));
    await db.into(db.videosLocal).insert(
          VideosLocalCompanion.insert(
            id: _videoId,
            observationId: Value(_obsId),
            createdAt: now,
            readyAt: Value(now),
          ),
        );
    final adapter = MediaAdapter(
      (options) => reply(
        200,
        remoteObservation(_obsId, videos: [remoteVideo(_videoId)]),
      ),
    );
    final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
    final container = ProviderContainer(
      overrides: [
        ...testOverrides(db),
        apiClientProvider.overrideWithValue(
          ApiClient(
            dio: dio,
            tokens: TokenManager(
              store: MemoryTokenStore(),
              refreshDio: buildDio('http://test/api/v1'),
            ),
          ),
        ),
        syncEngineProvider.overrideWithValue(_NoSync()),
      ],
    );
    addTearDown(container.dispose);
    final provider = observationDetailProvider(_obsId);
    container.listen(provider, (_, _) {});
    while (container.read(provider).loading) {
      await pumpEventQueue();
    }
    expect(container.read(provider).view!.videos.map((v) => v.id), [_videoId]);

    await container.read(observationsDaoProvider).saveLocal(
          observationRow(_obsId),
          removedVideoIds: [_videoId],
          now: now,
        );
    await (db.delete(db.videosLocal)..where((v) => v.id.equals(_videoId))).go();
    await pumpEventQueue();

    expect(container.read(provider).view!.videos, isEmpty);
  });
}
