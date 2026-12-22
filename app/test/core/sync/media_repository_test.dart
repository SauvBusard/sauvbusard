import 'dart:io';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/sync/media_repository.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';

import '../../support/media_server.dart';
import '../../support/test_app.dart';

const _videoId = '018f3333-0000-7000-8000-000000000001';
const _photoId = '018f3333-0000-7000-8000-000000000002';
const _obsId = '018f3333-0000-7000-8000-000000000003';

class _CountingSync implements SyncEngine {
  int calls = 0;

  @override
  Future<void> syncNow() async => calls++;
}

void main() {
  late AppDatabase db;
  late MediaAdapter adapter;
  late MediaRepository repository;
  late _CountingSync sync;
  late Directory dir;

  setUp(() {
    db = memoryDatabase();
    dir = Directory.systemTemp.createTempSync('sb_repo_test');
    adapter = MediaAdapter((options) {
      if (options.method == 'DELETE') return reply(204, null);
      return reply(200, {
        'id': _videoId,
        'status': 'ready',
        'bytes': 100,
        'received_bytes': 100,
        'created_at': '2026-06-15T08:00:00Z',
        'ready_at': '2026-06-15T09:00:00Z',
        'content_url': '/api/v1/videos/$_videoId/content?exp=9&u=u&sig=s',
        'content_url_expires_at': '2026-06-15T10:00:00Z',
      });
    });
    final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
    sync = _CountingSync();
    repository = MediaRepository(
      db: db,
      api: ApiClient(
        dio: dio,
        tokens: TokenManager(
          store: MemoryTokenStore(),
          refreshDio: buildDio('http://test/api/v1'),
        ),
      ),
      clock: FixedClock(DateTime.utc(2026, 6, 15, 9)),
      origin: 'http://test',
      sync: sync,
    );
  });

  tearDown(() async {
    await db.close();
    dir.deleteSync(recursive: true);
  });

  Future<void> addVideo({String? path, DateTime? readyAt}) => db
      .into(db.videosLocal)
      .insert(
        VideosLocalCompanion.insert(
          id: _videoId,
          observationId: const Value(_obsId),
          path: Value(path),
          readyAt: Value(readyAt),
          createdAt: DateTime.utc(2026, 6, 15, 8),
        ),
      );

  test(
    'playback prefers the local file and never persists a signed URL',
    () async {
      final file = File('${dir.path}/v.mp4')..writeAsBytesSync([1, 2, 3]);
      await addVideo(path: file.path);

      final local = await repository.playback(_videoId);

      expect(local, isA<LocalVideoPlayback>());
      expect(adapter.requests, isEmpty);
    },
  );

  test(
    'playback asks the server for a fresh signed URL once the MP4 is gone',
    () async {
      await addVideo(readyAt: DateTime.utc(2026, 6, 15, 9));

      final remote = await repository.playback(_videoId) as RemoteVideoPlayback;

      expect(
        remote.url,
        'http://test/api/v1/videos/$_videoId/content?exp=9&u=u&sig=s',
      );
      expect(remote.expiresAt, DateTime.utc(2026, 6, 15, 10));
      final row = (await db.select(db.videosLocal).get()).single;
      expect(row.toJson().toString(), isNot(contains('sig=')));
    },
  );

  test(
    'deleting a video that never reached the server removes row and file',
    () async {
      final file = File('${dir.path}/v.mp4')..writeAsBytesSync([1]);
      await addVideo(path: file.path);

      await repository.deleteVideo(_videoId);

      expect(await db.select(db.videosLocal).get(), isEmpty);
      expect(file.existsSync(), isFalse);
      expect(sync.calls, 0);
    },
  );

  test('deleting a ready video marks it and triggers a sync', () async {
    await addVideo(readyAt: DateTime.utc(2026, 6, 15, 9));

    await repository.deleteVideo(_videoId);

    expect((await db.select(db.videosLocal).get()).single.deletedAt, isNotNull);
    expect(sync.calls, 1);
  });

  test('deleting an uploaded photo marks it and triggers a sync', () async {
    await db
        .into(db.photosLocal)
        .insert(
          PhotosLocalCompanion.insert(
            id: _photoId,
            observationId: const Value(_obsId),
            createdAt: DateTime.utc(2026, 6, 15, 8),
            uploadedAt: Value(DateTime.utc(2026, 6, 15, 8, 5)),
          ),
        );

    await repository.deletePhoto(_photoId);

    expect(await repository.watchPhotos(observationId: _obsId).first, isEmpty);
    expect(sync.calls, 1);
  });

  test('restoring a video still in the local table clears deleted_at', () async {
    await addVideo(readyAt: DateTime.utc(2026, 6, 15, 9));
    await repository.deleteVideo(_videoId);
    adapter.requests.clear();

    expect(await repository.restoreVideo(_videoId), isTrue);

    expect((await db.select(db.videosLocal).get()).single.deletedAt, isNull);
    expect(adapter.requests, isEmpty);
  });

  test('restoring a media already deleted on the server uses the trash route', () async {
    expect(await repository.restoreVideo(_videoId), isTrue);
    expect(await repository.restorePhoto(_photoId), isTrue);

    expect(adapter.requests.map((r) => '${r.method} ${r.uri.path}'), [
      'POST /api/v1/trash/video/$_videoId/restore',
      'POST /api/v1/trash/photo/$_photoId/restore',
    ]);
    expect(sync.calls, 2);
  });
}
