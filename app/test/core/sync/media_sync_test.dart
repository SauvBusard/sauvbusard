import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/daos.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/sync/sync_service.dart';
import 'package:sauvbusard/core/sync/video_upload.dart';

import '../../support/media_server.dart';
import '../../support/test_app.dart';

const _obsId = '018f2222-0000-7000-8000-000000000001';
const _nestId = '018f2222-0000-7000-8000-000000000002';
const _videoId = '018f2222-0000-7000-8000-000000000003';
const _photoId = '018f2222-0000-7000-8000-000000000004';

final _t0 = DateTime.utc(2026, 6, 15, 8);

Uint8List _bytes(int length) =>
    Uint8List.fromList([for (var i = 0; i < length; i++) (i * 31 + 7) % 251]);

ObservationsCompanion _observation() => ObservationsCompanion(
  id: const Value(_obsId),
  authorId: const Value('user-1'),
  createdAt: Value(_t0),
  updatedAt: Value(_t0),
  observedAt: Value(_t0),
  lat: const Value(48.68),
  lon: const Value(5.89),
  locationSource: const Value('gps'),
  species: const Value('pygargus'),
  sex: const Value('male'),
  breedingIndex: const Value(2),
  tagStatus: const Value('undefined'),
  melanistic: const Value(false),
  count: const Value(1),
  notes: const Value(''),
);

Map<String, Object?> _emptyPull() => {
  'observations': <Object?>[],
  'nests': <Object?>[],
  'nest_visits': <Object?>[],
  'nest_chicks': <Object?>[],
  'next_cursor': 'c1',
  'has_more': false,
};

class _HookAdapter implements HttpClientAdapter {
  _HookAdapter(this.inner, this.before);

  final HttpClientAdapter inner;
  final Future<void> Function(RequestOptions options) before;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await before(options);
    return inner.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

class _Harness {
  _Harness({this.chunkBytes = videoChunkBytes, AppDatabase? database}) {
    db = database ?? memoryDatabase();
    dir = Directory.systemTemp.createTempSync('sb_media_test');
    adapter = MediaAdapter((options) {
      if (options.uri.path.endsWith('/sync/pull')) {
        return reply(200, pullBody ?? _emptyPull());
      }
      if (failWhen?.call(options) ?? false) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'down',
        );
      }
      return server.handle(options);
    });
    service = newService();
  }

  late final AppDatabase db;
  late final Directory dir;
  final int chunkBytes;
  late final MediaAdapter adapter;
  late SyncService service;
  final server = FakeVideoServer();
  final phases = <SyncPhase>[];
  final notices = <SyncNotice>[];
  final progress = <(String, VideoUploadProgress?)>[];
  var termsPrompts = 0;
  Map<String, Object?>? pullBody;
  bool online = true;
  bool Function(RequestOptions options)? failWhen;
  Future<void> Function(RequestOptions options)? beforeFetch;

  SyncService newService() {
    final dio = buildDio('http://test/api/v1')
      ..httpClientAdapter = _HookAdapter(
        adapter,
        (options) async => beforeFetch?.call(options),
      );
    final tokens = TokenManager(
      store: MemoryTokenStore(),
      refreshDio: buildDio('http://test/api/v1'),
    );
    return SyncService(
      api: ApiClient(dio: dio, tokens: tokens),
      db: db,
      clock: FixedClock(DateTime.utc(2026, 6, 15, 9)),
      canSync: () => true,
      isOnline: () async => online,
      onPhase: phases.add,
      onNotice: notices.add,
      onVideoProgress: (id, p) => progress.add((id, p)),
      onTermsRequired: () => termsPrompts++,
      chunkBytes: chunkBytes,
      scheduleRetry: (delay, action) => Timer(const Duration(days: 1), action),
    );
  }

  Future<File> addVideo(Uint8List data, {String? sha, int? declared}) async {
    final file = File('${dir.path}/$_videoId.mp4')..writeAsBytesSync(data);
    final digest = sha ?? sha256.convert(data).toString();
    server
      ..id = _videoId
      ..total = declared ?? data.length
      ..sha = digest;
    await db.observationsDao.saveLocal(
      _observation(),
      newVideos: [
        VideosLocalCompanion.insert(
          id: _videoId,
          observationId: const Value(_obsId),
          path: Value(file.path),
          bytes: Value(declared ?? data.length),
          sha256: Value(digest),
          durationMs: const Value(12000),
          width: const Value(1280),
          height: const Value(720),
          poster: Value(Uint8List.fromList([1, 2, 3])),
          posterThumb: Value(Uint8List.fromList([4, 5])),
          createdAt: _t0,
        ),
      ],
      now: _t0,
    );
    await db.outboxDao.remove(OutboxEntity.observation, _obsId);
    return file;
  }

  Future<VideosLocalData> video() => (db.select(
    db.videosLocal,
  )..where((v) => v.id.equals(_videoId))).getSingle();

  List<RequestOptions> requests(String method, String suffix) => adapter
      .requests
      .where((r) => r.method == method && r.uri.path.endsWith(suffix))
      .toList();

  Future<void> dispose({bool keepDb = false}) async {
    service.dispose();
    if (!keepDb) await db.close();
    dir.deleteSync(recursive: true);
  }
}

void main() {
  test(
    'a video goes up in chunks of at most 1 MiB and the local MP4 is removed',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final file = await h.addVideo(_bytes(2 * 1024 * 1024 + 1000));

      await h.service.syncNow();

      expect(h.server.ranges, [
        'bytes 0-1048575/2098152',
        'bytes 1048576-2097151/2098152',
        'bytes 2097152-2098151/2098152',
      ]);
      expect(h.server.ready, isTrue);
      expect(h.requests('POST', '/videos').length, 1);
      final form = h.requests('POST', '/videos').single.data as FormData;
      expect(form.fields.map((f) => f.key).toSet(), {
        'id',
        'observation_id',
        'bytes',
        'sha256',
      });
      expect(form.files.map((f) => f.key), ['poster', 'poster_thumb']);
      final row = await h.video();
      expect(row.readyAt, isNotNull);
      expect(row.path, isNull);
      expect(row.syncError, isNull);
      expect(row.poster, isNotNull);
      expect(row.urlPosterThumb, '/api/v1/videos/$_videoId/poster?size=thumb');
      expect(file.existsSync(), isFalse);
      expect(h.progress.last, (_videoId, null));
      expect(h.progress.where((e) => e.$2 != null).map((e) => e.$2!.sent), [
        1048576,
        2097152,
        2098152,
      ]);
      expect(h.phases.last, SyncPhase.upToDate);
    },
  );

  test('an interruption mid-file keeps received bytes and resumes at the server offset', () async {
    final h = _Harness(chunkBytes: 4);
    addTearDown(h.dispose);
    final file = await h.addVideo(_bytes(10));
    h.failWhen = (o) => o.method == 'PUT' && h.server.chunks == 1;

    await h.service.syncNow();

    expect(h.phases.last, SyncPhase.failed);
    expect((await h.video()).receivedBytes, 4);
    expect(h.server.received.length, 4);
    expect(file.existsSync(), isTrue);

    h.failWhen = null;
    await h.service.syncNow();

    final ranges = h.adapter.requests
        .where((r) => r.method == 'PUT')
        .map((r) => r.headers['Content-Range'])
        .toList();
    expect(ranges, [
      'bytes 0-3/10',
      'bytes 4-7/10',
      'bytes 4-7/10',
      'bytes 8-9/10',
    ]);
    expect(h.server.ready, isTrue);
    expect(file.existsSync(), isFalse);
    expect((await h.video()).readyAt, isNotNull);
  });

  test(
    'a video deleted during its upload stops and is removed from the server',
    () async {
      final h = _Harness(chunkBytes: 4);
      addTearDown(h.dispose);
      final file = await h.addVideo(_bytes(10));
      h.server.override = (options) =>
          options.method == 'DELETE' ? reply(204, null) : null;
      h.beforeFetch = (options) async {
        if (options.method == 'PUT' && h.server.chunks == 1) {
          await (h.db.delete(h.db.videosLocal)).go();
        }
      };

      await h.service.syncNow();

      expect(h.server.ranges, ['bytes 0-3/10', 'bytes 4-7/10']);
      expect(h.requests('DELETE', '/videos/$_videoId'), hasLength(1));
      expect(await h.db.select(h.db.videosLocal).get(), isEmpty);
      expect(h.progress.last, (_videoId, null));
      expect(h.phases.last, SyncPhase.upToDate);
      expect(file.existsSync(), isTrue);
    },
  );

  test('a video deleted while its local file disappears mid-upload is abandoned without error', () async {
    final h = _Harness(chunkBytes: 4);
    addTearDown(h.dispose);
    final file = await h.addVideo(_bytes(10));
    h.server.override = (options) =>
        options.method == 'DELETE' ? reply(204, null) : null;
    h.beforeFetch = (options) async {
      if (options.method == 'PUT' && h.server.chunks == 0) {
        await (h.db.update(h.db.videosLocal))
            .write(VideosLocalCompanion(deletedAt: Value(_t0)));
        file.deleteSync();
      }
    };

    await h.service.syncNow();

    expect(h.requests('DELETE', '/videos/$_videoId'), hasLength(1));
    expect(h.phases.last, SyncPhase.upToDate);
  });

  test('a finalisation that failed after the last byte is retried by resending the last chunk', () async {
    final h = _Harness(chunkBytes: 4);
    addTearDown(h.dispose);
    final file = await h.addVideo(_bytes(10));
    h.server.transientFinalisationFailures = 1;

    await h.service.syncNow();

    expect(h.phases.last, SyncPhase.failed);
    expect(h.server.received.length, 10);
    expect(h.server.ready, isFalse);
    expect((await h.video()).syncError, isNull);
    expect(file.existsSync(), isTrue);

    await h.service.syncNow();

    expect(h.server.ready, isTrue);
    expect(h.server.ranges.last, 'bytes 8-9/10');
    expect(h.phases.last, SyncPhase.upToDate);
    expect((await h.video()).readyAt, isNotNull);
    expect((await h.video()).syncError, isNull);
    expect(file.existsSync(), isFalse);
  });

  test(
    'a restart between chunks resumes from the offset the server reports',
    () async {
      final h = _Harness(chunkBytes: 4);
      addTearDown(h.dispose);
      await h.addVideo(_bytes(10));
      h.failWhen = (o) => o.method == 'PUT' && h.server.chunks == 2;
      await h.service.syncNow();
      expect(h.server.received.length, 8);

      h.failWhen = null;
      h.service.dispose();
      h.service = h.newService();
      await h.service.syncNow();

      final ranges = h.server.ranges;
      expect(ranges, ['bytes 0-3/10', 'bytes 4-7/10', 'bytes 8-9/10']);
      expect(h.server.ready, isTrue);
    },
  );

  test(
    'upload_offset_mismatch resumes from the Upload-Offset header',
    () async {
      final h = _Harness(chunkBytes: 4);
      addTearDown(h.dispose);
      await h.addVideo(_bytes(10));
      h.server.received.addAll(_bytes(10).sublist(0, 8));

      h.server.override = (options) => options.method == 'POST'
          ? reply(200, {...h.server.record(), 'received_bytes': 0})
          : null;
      await h.service.syncNow();

      expect(h.server.ranges, ['bytes 0-3/10', 'bytes 8-9/10']);
      expect(h.server.ready, isTrue);
    },
  );

  test(
    'an upload purged by the server (404) is created again from the start',
    () async {
      final h = _Harness(chunkBytes: 5);
      addTearDown(h.dispose);
      await h.addVideo(_bytes(10));
      var expired = true;
      h.server.override = (options) {
        if (options.method == 'PUT' && expired) {
          expired = false;
          return reply(404, problem(404, 'not_found'));
        }
        return null;
      };

      await h.service.syncNow();

      expect(h.requests('POST', '/videos').length, 2);
      expect(h.server.ready, isTrue);
      expect((await h.video()).syncError, isNull);
    },
  );

  test(
    'a checksum mismatch reported by the server is a visible, final refusal',
    () async {
      final h = _Harness(chunkBytes: 5);
      addTearDown(h.dispose);
      final file = await h.addVideo(_bytes(10));
      h.server.sha = '0' * 64;

      await h.service.syncNow();

      final row = await h.video();
      expect(row.syncError, 'upload_checksum_mismatch');
      expect(row.receivedBytes, 0);
      expect(file.existsSync(), isTrue);
      final sent = h.adapter.requests.length;

      await h.service.syncNow();

      expect(h.requests('POST', '/videos').length, 1);
      expect(h.adapter.requests.where((r) => r.method == 'PUT').length, 2);
      expect(h.adapter.requests.length - sent, 1);
    },
  );

  test(
    'a file altered on the device is refused without any network call',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.addVideo(_bytes(10), sha: 'f' * 64);

      await h.service.syncNow();

      expect((await h.video()).syncError, 'upload_checksum_mismatch');
      expect(h.requests('POST', '/videos'), isEmpty);
    },
  );

  test('a missing file is refused as file_missing', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    final file = await h.addVideo(_bytes(10));
    file.deleteSync();

    await h.service.syncNow();

    expect((await h.video()).syncError, 'file_missing');
    expect(h.requests('POST', '/videos'), isEmpty);
  });

  const refusals = <(int, String, bool)>[
    (422, 'validation', true),
    (422, 'media_unsupported_format', true),
    (422, 'media_dimensions_exceeded', true),
    (422, 'media_orientation_not_applied', true),
    (422, 'media_thumbnail_mismatch', true),
    (422, 'video_codec_unsupported', true),
    (422, 'video_extra_tracks', true),
    (422, 'video_too_long', true),
    (422, 'video_too_short', true),
    (422, 'video_frame_rate_exceeded', true),
    (422, 'video_bitrate_exceeded', true),
    (422, 'upload_checksum_mismatch', true),
    (409, 'media_limit_reached', false),
    (409, 'video_quota_exceeded', false),
    (413, 'media_too_large', false),
    (413, 'payload_too_large', false),
    (507, 'storage_full', false),
    (403, 'forbidden', false),
  ];
  for (final (status, code, atEnd) in refusals) {
    test('$status $code is stored on the video and never sent again', () async {
      final h = _Harness(chunkBytes: 5);
      addTearDown(h.dispose);
      await h.addVideo(_bytes(10));
      if (atEnd) {
        h.server.refuseAtEnd = code;
      } else {
        h.server.override = (options) => options.method == 'POST'
            ? reply(status, problem(status, code))
            : null;
      }

      await h.service.syncNow();

      expect((await h.video()).syncError, code);
      expect(h.phases.last, SyncPhase.upToDate);
      final calls = h.adapter.requests.length;

      await h.service.syncNow();

      expect(
        h.adapter.requests
            .skip(calls)
            .where((r) => r.uri.path.contains('/videos')),
        isEmpty,
      );
    });
  }

  test('a server error keeps the video pending without an error', () async {
    final h = _Harness(chunkBytes: 5);
    addTearDown(h.dispose);
    await h.addVideo(_bytes(10));
    h.server.override = (options) =>
        options.method == 'PUT' ? reply(503, problem(503, 'internal')) : null;

    await h.service.syncNow();

    final row = await h.video();
    expect(row.syncError, isNull);
    expect(row.readyAt, isNull);
    expect(h.phases.last, SyncPhase.failed);
  });

  test('account_pending waits quietly and keeps the video', () async {
    final h = _Harness(chunkBytes: 5);
    addTearDown(h.dispose);
    await h.addVideo(_bytes(10));
    h.server.override = (options) => options.method == 'POST'
        ? reply(403, problem(403, 'account_pending'))
        : null;

    await h.service.syncNow();

    expect((await h.video()).syncError, isNull);
    expect(h.phases.last, SyncPhase.idle);
    expect(h.termsPrompts, 0);
  });

  test(
    'a terms refusal asks to accept the rules and keeps the video',
    () async {
      final h = _Harness(chunkBytes: 5);
      addTearDown(h.dispose);
      await h.addVideo(_bytes(10));
      h.server.override = (options) => options.method == 'POST'
          ? reply(403, problem(403, 'forbidden', detail: 'terms_required'))
          : null;

      await h.service.syncNow();

      expect((await h.video()).syncError, isNull);
      expect(h.termsPrompts, 1);
      expect(h.phases.last, SyncPhase.idle);
    },
  );

  test(
    'videos wait for their parent and go one at a time after photos',
    () async {
      final h = _Harness(chunkBytes: 5);
      addTearDown(h.dispose);
      await h.addVideo(_bytes(10));
      await h.db.outboxDao.enqueue(OutboxEntity.observation, _obsId, _t0);
      h.server.override = (options) => options.uri.path.endsWith('/sync/push')
          ? reply(200, {'results': <Object?>[]})
          : null;

      await h.service.syncNow();

      expect(h.requests('POST', '/videos'), isEmpty);
    },
  );

  test(
    'a create answered with a ready video finalises without sending chunks',
    () async {
      final h = _Harness();
      addTearDown(h.dispose);
      final file = await h.addVideo(_bytes(10));
      h.server.ready = true;

      await h.service.syncNow();

      expect(h.requests('PUT', '/content'), isEmpty);
      expect((await h.video()).readyAt, isNotNull);
      expect(file.existsSync(), isFalse);
    },
  );

  test('a ready video removed locally is deleted on the server', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.addVideo(_bytes(10));
    await (h.db.update(
      h.db.videosLocal,
    )).write(VideosLocalCompanion(readyAt: Value(_t0), deletedAt: Value(_t0)));
    h.server.override = (options) =>
        options.method == 'DELETE' ? reply(204, null) : null;

    await h.service.syncNow();

    expect(h.requests('DELETE', '/videos/$_videoId'), hasLength(1));
    expect(await h.db.select(h.db.videosLocal).get(), isEmpty);
  });

  test('a video restored while its server deletion is in flight is kept and restored on the server', () async {
    final h = _Harness();
    addTearDown(h.dispose);
    await h.addVideo(_bytes(10));
    await (h.db.update(
      h.db.videosLocal,
    )).write(VideosLocalCompanion(readyAt: Value(_t0), deletedAt: Value(_t0)));
    h.server.override = (options) =>
        options.method == 'DELETE' || options.uri.path.endsWith('/restore')
        ? reply(204, null)
        : null;
    h.beforeFetch = (options) async {
      if (options.method == 'DELETE') {
        await (h.db.update(h.db.videosLocal))
            .write(const VideosLocalCompanion(deletedAt: Value(null)));
      }
    };

    await h.service.syncNow();

    expect(h.requests('DELETE', '/videos/$_videoId'), hasLength(1));
    expect(h.requests('POST', '/trash/video/$_videoId/restore'), hasLength(1));
    final kept = await h.video();
    expect(kept.deletedAt, isNull);
    expect(kept.readyAt, isNotNull);
  });

  group('photos', () {
    Future<void> addPhoto(_Harness h, {Uint8List? thumb}) async {
      await h.db.observationsDao.saveLocal(
        _observation(),
        newPhotos: [
          PhotosLocalCompanion.insert(
            id: _photoId,
            observationId: const Value(_obsId),
            data: Value(_bytes(20)),
            thumb: Value(thumb),
            createdAt: _t0,
          ),
        ],
        now: _t0,
      );
      await h.db.outboxDao.remove(OutboxEntity.observation, _obsId);
    }

    test(
      'the multipart carries file and thumb, and the local thumb is cleared',
      () async {
        final h = _Harness();
        addTearDown(h.dispose);
        await addPhoto(h, thumb: _bytes(5));
        h.server.override = (options) => options.uri.path.endsWith('/photos')
            ? reply(201, {
                'id': _photoId,
                'url_thumb': '/api/v1/photos/$_photoId?size=thumb',
                'url_full': '/api/v1/photos/$_photoId',
              })
            : null;

        await h.service.syncNow();

        final form = h.requests('POST', '/photos').single.data as FormData;
        expect(form.files.map((f) => f.key), ['file', 'thumb']);
        expect(form.files.last.value.length, 5);
        final row = (await h.db.observationsDao.photos(_obsId)).single;
        expect(row.thumb, isNull);
        expect(row.uploadedAt, isNotNull);
      },
    );

    test(
      'a failed upload is retried with the same thumb after a restart',
      () async {
        final h = _Harness();
        addTearDown(h.dispose);
        await addPhoto(h, thumb: _bytes(5));
        h.failWhen = (o) => o.uri.path.endsWith('/photos');

        await h.service.syncNow();

        expect(h.phases.last, SyncPhase.failed);
        var row = (await h.db.observationsDao.photos(_obsId)).single;
        expect(row.thumb, isNotNull);
        expect(row.uploadedAt, isNull);

        h.failWhen = null;
        h.server.override = (options) => options.uri.path.endsWith('/photos')
            ? reply(201, {'id': _photoId, 'url_thumb': '/t', 'url_full': '/f'})
            : null;
        h.service.dispose();
        h.service = h.newService();
        await h.service.syncNow();

        row = (await h.db.observationsDao.photos(_obsId)).single;
        expect(row.uploadedAt, isNotNull);
        expect(row.thumb, isNull);
      },
    );

    test('a photo restored while its server deletion is in flight is kept and restored on the server', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await addPhoto(h);
      await (h.db.update(h.db.photosLocal)).write(
        PhotosLocalCompanion(uploadedAt: Value(_t0), deletedAt: Value(_t0)),
      );
      h.server.override = (options) =>
          options.method == 'DELETE' || options.uri.path.endsWith('/restore')
          ? reply(204, null)
          : null;
      h.beforeFetch = (options) async {
        if (options.method == 'DELETE') {
          await (h.db.update(h.db.photosLocal))
              .write(const PhotosLocalCompanion(deletedAt: Value(null)));
        }
      };

      await h.service.syncNow();

      expect(h.requests('DELETE', '/photos/$_photoId'), hasLength(1));
      expect(
        h.requests('POST', '/trash/photo/$_photoId/restore'),
        hasLength(1),
      );
      final kept = (await h.db.observationsDao.photos(_obsId)).single;
      expect(kept.deletedAt, isNull);
    });

    test('a refused photo is removed and announced', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await addPhoto(h, thumb: _bytes(5));
      h.server.override = (options) => options.uri.path.endsWith('/photos')
          ? reply(422, problem(422, 'media_dimensions_exceeded'))
          : null;

      await h.service.syncNow();

      expect(await h.db.observationsDao.photos(_obsId), isEmpty);
      expect(h.notices, contains(SyncNotice.photoRefused));
    });

    test('account_pending never discards a photo', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await addPhoto(h, thumb: _bytes(5));
      h.server.override = (options) => options.uri.path.endsWith('/photos')
          ? reply(403, problem(403, 'account_pending'))
          : null;

      await h.service.syncNow();

      expect(await h.db.observationsDao.photos(_obsId), hasLength(1));
      expect(h.phases.last, SyncPhase.idle);
    });
  });

  group('pull', () {
    Map<String, Object?> record({
      List<Object?> videos = const [],
      List<Object?> photos = const [],
    }) => {
      'id': _nestId,
      'author_id': 'user-1',
      'author_pseudonym': 'obs_alice',
      'created_at': _t0.toIso8601String(),
      'updated_at': _t0.toIso8601String(),
      'deleted_at': null,
      'species': 'pygargus',
      'season_year': 2026,
      'sheet_type': 'NID',
      'nest_type': 'birth',
      'status': 'suspected',
      'lat': 48.68,
      'lon': 5.89,
      'photos': photos,
      'videos': videos,
    };

    test('server videos and photos of a nest become local metadata without signed URLs', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.server
        ..id = _videoId
        ..ready = true
        ..total = 1000;
      h.pullBody = {
        ..._emptyPull(),
        'nests': [
          record(
            videos: [h.server.record()],
            photos: [
              {
                'id': _photoId,
                'width': 2048,
                'height': 1536,
                'bytes': 200000,
                'created_at': _t0.toIso8601String(),
                'url_thumb': '/api/v1/photos/$_photoId?size=thumb',
                'url_full': '/api/v1/photos/$_photoId',
              },
            ],
          ),
        ],
      };

      await h.service.syncNow();

      final video = await h.video();
      expect(video.nestId, _nestId);
      expect(video.readyAt, isNotNull);
      expect(video.durationMs, 12000);
      expect(video.urlPoster, '/api/v1/videos/$_videoId/poster');
      expect(video.path, isNull);
      expect(video.toJson().toString(), isNot(contains('sig=')));
      final photos = await h.db.select(h.db.photosLocal).get();
      expect(photos.single.nestId, _nestId);
      expect(photos.single.urlThumb, contains('size=thumb'));
    });

    test('a video trashed elsewhere disappears at the next pull', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      h.server
        ..id = _videoId
        ..ready = true;
      h.pullBody = {
        ..._emptyPull(),
        'nests': [
          record(videos: [h.server.record()]),
        ],
      };
      await h.service.syncNow();
      expect(await h.db.select(h.db.videosLocal).get(), hasLength(1));

      h.pullBody = {
        ..._emptyPull(),
        'nests': [record()],
      };
      await h.service.syncNow();

      expect(await h.db.select(h.db.videosLocal).get(), isEmpty);
    });

    test(
      'a local upload the server reports ready drops the MP4 on pull',
      () async {
        final h = _Harness();
        addTearDown(h.dispose);
        final file = await h.addVideo(_bytes(10));
        h.server.ready = true;
        final observation = {
          'id': _obsId,
          'author_id': 'user-1',
          'created_at': _t0.toIso8601String(),
          'updated_at': _t0.toIso8601String(),
          'deleted_at': null,
          'observed_at': _t0.toIso8601String(),
          'lat': 48.68,
          'lon': 5.89,
          'location_source': 'gps',
          'species': 'pygargus',
          'sex': 'male',
          'breeding_index': 2,
          'tag_status': 'undefined',
          'melanistic': false,
          'count': 1,
          'notes': '',
          'photos': <Object?>[],
          'videos': [h.server.record()],
        };
        await (h.db.update(h.db.observations))
            .write(ObservationsCompanion(deletedAt: Value(_t0)));
        h.pullBody = {
          ..._emptyPull(),
          'observations': [observation],
        };

        await h.service.syncNow();

        expect((await h.video()).readyAt, isNotNull);
        expect(file.existsSync(), isFalse);
      },
    );
  });

  group('trash', () {
    test(
      'a deletion is pushed with deleted_at and a restore with deleted_at null',
      () async {
        final h = _Harness();
        addTearDown(h.dispose);
        await h.db.observationsDao.saveLocal(_observation(), now: _t0);
        await h.db.outboxDao.remove(OutboxEntity.observation, _obsId);
        final pushes = <Map<String, dynamic>>[];
        h.server.override = (options) {
          if (options.uri.path.endsWith('/sync/push')) {
            final body = options.data as Map<String, dynamic>;
            pushes.add(
              (body['observations'] as List).single as Map<String, dynamic>,
            );
            return reply(200, {
              'results': [
                {'entity': 'observation', 'id': _obsId, 'status': 'applied'},
              ],
            });
          }
          return null;
        };

        await h.db.observationsDao.softDelete(
          _obsId,
          DateTime.utc(2026, 6, 15, 9),
        );
        await h.service.syncNow();
        await h.db.observationsDao.restore(
          _obsId,
          DateTime.utc(2026, 6, 15, 9, 5),
        );
        await h.service.syncNow();

        expect(pushes[0]['deleted_at'], '2026-06-15T09:00:00.000Z');
        expect(pushes[1]['deleted_at'], isNull);
        expect(pushes[1]['updated_at'], '2026-06-15T09:05:00.000Z');
        expect(await h.db.outboxDao.count(), 0);
      },
    );

    test('the pull applies deleted_at from the server', () async {
      final h = _Harness();
      addTearDown(h.dispose);
      await h.db.observationsDao.saveLocal(_observation(), now: _t0);
      await h.db.outboxDao.remove(OutboxEntity.observation, _obsId);
      h.pullBody = {
        ..._emptyPull(),
        'observations': [
          {
            'id': _obsId,
            'author_id': 'user-1',
            'created_at': _t0.toIso8601String(),
            'updated_at': DateTime.utc(2026, 6, 15, 9).toIso8601String(),
            'deleted_at': DateTime.utc(2026, 6, 15, 9).toIso8601String(),
            'observed_at': _t0.toIso8601String(),
            'lat': 48.68,
            'lon': 5.89,
            'location_source': 'gps',
            'species': 'pygargus',
            'sex': 'male',
            'breeding_index': 2,
            'tag_status': 'undefined',
            'melanistic': false,
            'count': 1,
            'notes': '',
          },
        ],
      };

      await h.service.syncNow();

      expect((await h.db.observationsDao.byId(_obsId))!.deletedAt, isNotNull);
      expect(await h.db.observationsDao.live(), isEmpty);
    });
  });
}
