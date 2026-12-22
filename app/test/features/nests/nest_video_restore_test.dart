import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/features/nests/nests_providers.dart';

import '../../support/media_server.dart';
import '../../support/test_app.dart';

const _videoId = '018f4444-0000-7000-8000-000000000011';
const _nestId = '018f4444-0000-7000-8000-000000000012';

class _NoSync implements SyncEngine {
  @override
  Future<void> syncNow() async {}
}

void main() {
  test('undoing the deletion of a video already removed from the device brings it back', () async {
    final db = memoryDatabase();
    addTearDown(db.close);
    final adapter = MediaAdapter((options) => reply(200, {'id': _videoId}));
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

    final restored = await container
        .read(nestActionsProvider)
        .restoreVideo(
          const NestVideoView(
            id: _videoId,
            urlPosterThumb: '/api/v1/videos/$_videoId/poster?size=thumb',
            durationMs: 12000,
          ),
          _nestId,
        );

    expect(restored, isTrue);
    final rows = await db.select(db.videosLocal).get();
    expect(rows.single.id, _videoId);
    expect(rows.single.nestId, _nestId);
    expect(rows.single.deletedAt, isNull);
    expect(rows.single.readyAt, isNotNull);
  });
}
