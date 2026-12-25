import 'dart:async';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/clock.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/sync/sync_service.dart';

import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';

const _obsId = '018f1111-0000-7000-8000-000000000001';
const _nestId = '018f1111-0000-7000-8000-000000000002';
const _visitId = '018f1111-0000-7000-8000-000000000003';
const _photoId = '018f1111-0000-7000-8000-000000000004';

final _t0 = DateTime.utc(2026, 6, 15, 8);

ObservationsCompanion _observation({DateTime? updatedAt, int count = 1}) {
  return ObservationsCompanion(
    id: const Value(_obsId),
    authorId: const Value('user-1'),
    createdAt: Value(_t0),
    updatedAt: Value(updatedAt ?? _t0),
    observedAt: Value(_t0),
    lat: const Value(48.68),
    lon: const Value(5.89),
    locationSource: const Value('gps'),
    species: const Value('pygargus'),
    sex: const Value('male'),
    breedingIndex: const Value(2),
    tagStatus: const Value('undefined'),
    melanistic: const Value(false),
    count: Value(count),
    notes: const Value(''),
  );
}

NestsCompanion _nest() {
  return NestsCompanion(
    id: const Value(_nestId),
    createdAt: Value(_t0),
    updatedAt: Value(_t0),
    species: const Value('pygargus'),
    seasonYear: const Value(2026),
    sheetType: const Value('NID'),
    nestType: const Value('birth'),
    status: const Value('suspected'),
    lat: const Value(48.68),
    lon: const Value(5.89),
  );
}

Map<String, Object?> _observationRecord({
  required DateTime updatedAt,
  int count = 1,
  List<Map<String, Object?>> photos = const [],
}) {
  return {
    'id': _obsId,
    'author_id': 'user-1',
    'author_pseudonym': 'obs_alice',
    'created_at': _t0.toIso8601String(),
    'updated_at': updatedAt.toIso8601String(),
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
    'count': count,
    'notes': '',
    'location_precision': 'exact',
    'sensitive': false,
    'photos': photos,
    'votes_up': 0,
    'votes_down': 0,
    'score': 0,
    'my_vote': null,
  };
}

Map<String, Object?> _problem(int status, String code) => {
      'type': 'about:blank',
      'title': code,
      'status': status,
      'code': code,
    };

class _Harness {
  _Harness(this.handler) {
    db = memoryDatabase();
    final dio = buildDio('http://test/api/v1');
    adapter = FakeAdapter((options) => handler(this, options));
    dio.httpClientAdapter = adapter;
    final tokens = TokenManager(
      store: MemoryTokenStore(),
      refreshDio: buildDio('http://test/api/v1'),
    );
    service = SyncService(
      api: ApiClient(dio: dio, tokens: tokens),
      db: db,
      clock: FixedClock(DateTime.utc(2026, 6, 15, 9)),
      canSync: () => allowed,
      isOnline: () async => online,
      onPhase: phases.add,
      onNotice: notices.add,
      scheduleRetry: (delay, action) {
        delays.add(delay);
        retryActions.add(action);
        return Timer(const Duration(days: 1), action);
      },
    );
  }

  final Future<({int status, Object? body})> Function(
    _Harness harness,
    RequestOptions options,
  ) handler;
  late final AppDatabase db;
  late final FakeAdapter adapter;
  late final SyncService service;
  final phases = <SyncPhase>[];
  final notices = <SyncNotice>[];
  final delays = <Duration>[];
  final retryActions = <void Function()>[];
  bool allowed = true;
  bool online = true;

  List<RequestOptions> requestsTo(String path) =>
      adapter.requests.where((r) => r.uri.path.endsWith(path)).toList();

  Future<void> dispose() async {
    service.dispose();
    await db.close();
  }
}

Future<({int status, Object? body})> _emptyPull() async => (
      status: 200,
      body: {
        'observations': <Object?>[],
        'nests': <Object?>[],
        'nest_visits': <Object?>[],
        'nest_chicks': <Object?>[],
        'next_cursor': 'c1',
        'has_more': false,
      },
    );

void main() {
  test('retry delay doubles from 5 s and is capped at 5 min', () {
    expect(
      [for (var i = 1; i <= 8; i++) syncRetryDelay(i).inSeconds],
      [5, 10, 20, 40, 80, 160, 300, 300],
    );
  });

  test('a manual sync joining an in-flight run or following a finished one never fails', () async {
    final gate = Completer<void>();
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        await gate.future;
        return (status: 200, body: {'results': <Object?>[]});
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    final first = h.service.syncNow();
    await Future<void>.delayed(Duration.zero);
    final second = h.service.syncNow();
    gate.complete();
    await Future.wait([first, second]);
    await h.service.syncNow();
    expect(h.phases.contains(SyncPhase.failed), isFalse);
    expect(h.phases.last, SyncPhase.upToDate);
    expect(h.notices, isEmpty);
    expect(h.service.retryScheduled, isFalse);
  });

  test('a sync requested right as a run ends is not lost', () async {
    final h = _Harness((h, options) async => options.uri.path.endsWith('/sync/push')
        ? (status: 200, body: {'results': <Object?>[]})
        : _emptyPull());
    addTearDown(h.dispose);
    final first = h.service.syncNow();
    await first;
    final again = h.service.syncNow();
    await again;
    expect(h.requestsTo('/sync/pull').length, 2);
  });

  test('push sends parents first, clears the outbox and stores server fields', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        final body = options.data as Map<String, dynamic>;
        expect(
          body.keys.toList(),
          ['nests', 'observations', 'nest_visits', 'nest_chicks', 'field_days'],
        );
        expect((body['nests'] as List).length, 1);
        expect((body['observations'] as List).length, 1);
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'nest',
                'id': _nestId,
                'status': 'applied',
                'server_record': {
                  ..._nestJson(),
                  'national_code': '26CP54528A',
                },
              },
              {
                'entity': 'observation',
                'id': _obsId,
                'status': 'applied',
                'server_record': _observationRecord(updatedAt: _t0),
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    final now = DateTime.utc(2026, 6, 15, 9);
    await h.db.observationsDao.saveLocal(_observation(), now: now);
    await h.db.nestsDao.saveNest(_nest(), now: now);

    await h.service.syncNow();

    expect(await h.db.outboxDao.count(), 0);
    expect((await h.db.nestsDao.nestById(_nestId))!.nationalCode, '26CP54528A');
    expect(h.phases.last, SyncPhase.upToDate);
    expect(await h.db.kvDao.syncValue(pullCursorKey), 'c1');
  });

  test('photos are uploaded after the parent is applied and kept locally', () async {
    final h = _Harness((h, options) async {
      final path = options.uri.path;
      if (path.endsWith('/sync/push')) {
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'observation',
                'id': _obsId,
                'status': 'applied',
                'server_record': _observationRecord(updatedAt: _t0),
              },
            ],
          },
        );
      }
      if (path.endsWith('/photos')) {
        final form = options.data as FormData;
        expect(form.files.map((f) => f.key), ['file', 'thumb']);
        return (
          status: 201,
          body: {
            'id': _photoId,
            'url_thumb': '/api/v1/photos/$_photoId?size=thumb',
            'url_full': '/api/v1/photos/$_photoId',
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.observationsDao.saveLocal(
      _observation(),
      newPhotos: [
        PhotosLocalCompanion.insert(
          id: _photoId,
          observationId: const Value(_obsId),
          data: Value(Uint8List.fromList([1, 2, 3])),
          thumb: Value(Uint8List.fromList([4, 5])),
          createdAt: _t0,
        ),
      ],
      now: DateTime.utc(2026, 6, 15, 9),
    );

    await h.service.syncNow();

    expect(h.requestsTo('/photos').length, 1);
    final photos = await h.db.observationsDao.photos(_obsId);
    expect(photos.single.uploadedAt, isNotNull);
    expect(photos.single.data, isNotNull);
    expect(photos.single.urlFull, '/api/v1/photos/$_photoId');
  });

  test('stale replaces the local row and announces a newer server version', () async {
    final serverTime = _t0.add(const Duration(minutes: 10));
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'observation',
                'id': _obsId,
                'status': 'stale',
                'server_record': _observationRecord(updatedAt: serverTime, count: 7),
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.observationsDao.saveLocal(
      _observation(count: 4),
      now: DateTime.utc(2026, 6, 15, 9),
    );

    await h.service.syncNow();

    final row = (await h.db.observationsDao.byId(_obsId))!;
    expect(row.count, 7);
    expect(await h.db.outboxDao.count(), 0);
    expect(h.notices, [SyncNotice.conflict]);
  });

  test('stale with the same timestamp is silent', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'observation',
                'id': _obsId,
                'status': 'stale',
                'server_record': _observationRecord(updatedAt: _t0),
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.observationsDao.saveLocal(
      _observation(),
      now: DateTime.utc(2026, 6, 15, 9),
    );

    await h.service.syncNow();

    expect(h.notices, isEmpty);
    expect(await h.db.outboxDao.count(), 0);
  });

  test('invalid marks the row in error and leaves the outbox', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'observation',
                'id': _obsId,
                'status': 'invalid',
                'error': {
                  ..._problem(422, 'validation'),
                  'errors': [
                    {'field': 'count', 'message': 'Au moins 1'},
                  ],
                },
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.observationsDao.saveLocal(
      _observation(),
      now: DateTime.utc(2026, 6, 15, 9),
    );

    await h.service.syncNow();

    expect((await h.db.observationsDao.byId(_obsId))!.syncError, 'Au moins 1');
    expect(await h.db.outboxDao.count(), 0);
  });

  test('a row edited during the push stays in the outbox', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        await h.db.observationsDao.saveLocal(
          _observation(updatedAt: _t0.add(const Duration(minutes: 1)), count: 5),
          now: DateTime.utc(2026, 6, 15, 9, 1),
        );
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'observation',
                'id': _obsId,
                'status': 'applied',
                'server_record': _observationRecord(updatedAt: _t0),
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.observationsDao.saveLocal(
      _observation(),
      now: DateTime.utc(2026, 6, 15, 9),
    );

    await h.service.syncNow();

    expect(await h.db.outboxDao.count(), 1);
    expect((await h.db.observationsDao.byId(_obsId))!.count, 5);
  });

  test('pull follows has_more and stores the cursor', () async {
    var pages = 0;
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/pull')) {
        pages++;
        if (pages == 1) {
          expect(options.queryParameters.containsKey('cursor'), isFalse);
          return (
            status: 200,
            body: {
              'observations': [_observationRecord(updatedAt: _t0, count: 9)],
              'nests': [_nestJson()],
              'nest_visits': <Object?>[],
              'nest_chicks': <Object?>[],
              'next_cursor': 'c1',
              'has_more': true,
            },
          );
        }
        expect(options.queryParameters['cursor'], 'c1');
        return (
          status: 200,
          body: {
            'observations': <Object?>[],
            'nests': <Object?>[],
            'nest_visits': <Object?>[],
            'nest_chicks': <Object?>[],
            'next_cursor': 'c2',
            'has_more': false,
          },
        );
      }
      return (status: 200, body: {'results': <Object?>[]});
    });
    addTearDown(h.dispose);

    await h.service.syncNow();

    expect(pages, 2);
    expect(await h.db.kvDao.syncValue(pullCursorKey), 'c2');
    expect((await h.db.observationsDao.byId(_obsId))!.count, 9);
    expect(await h.db.nestsDao.nestById(_nestId), isNotNull);
  });

  test('pull keeps a pending local edit', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        return (status: 500, body: _problem(500, 'internal'));
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.observationsDao.saveLocal(
      _observation(count: 4),
      now: DateTime.utc(2026, 6, 15, 9),
    );
    await h.service.syncNow();
    expect(await h.db.outboxDao.count(), 1);
    expect((await h.db.observationsDao.byId(_obsId))!.count, 4);
  });

  test('410 clears the cursor and restarts the pull without losing the outbox', () async {
    var calls = 0;
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/pull')) {
        calls++;
        if (calls == 1) {
          expect(options.queryParameters['cursor'], 'old');
          return (status: 410, body: _problem(410, 'cursor_expired'));
        }
        expect(options.queryParameters.containsKey('cursor'), isFalse);
        return _emptyPull();
      }
      return (status: 200, body: {'results': <Object?>[]});
    });
    addTearDown(h.dispose);
    await h.db.kvDao.setSyncValue(pullCursorKey, 'old');

    await h.service.syncNow();

    expect(calls, 2);
    expect(await h.db.kvDao.syncValue(pullCursorKey), 'c1');
    expect(h.phases.last, SyncPhase.upToDate);
  });

  test('server errors keep the outbox, flag failure and back off', () async {
    final h = _Harness((h, options) async {
      return (status: 500, body: _problem(500, 'internal'));
    });
    addTearDown(h.dispose);
    await h.db.nestsDao.saveVisit(
      NestVisitsCompanion(
        id: const Value(_visitId),
        nestId: const Value(_nestId),
        createdAt: Value(_t0),
        updatedAt: Value(_t0),
        visitedAt: Value(_t0),
      ),
      now: DateTime.utc(2026, 6, 15, 9),
    );

    await h.service.syncNow();
    h.retryActions.last();
    await h.service.settled;

    expect(h.phases.last, SyncPhase.failed);
    expect(await h.db.outboxDao.count(), 1);
    expect(h.delays, [const Duration(seconds: 5), const Duration(seconds: 10)]);
  });

  test('network loss while offline goes back to idle', () async {
    final h = _Harness((h, options) async {
      throw DioException.connectionError(requestOptions: options, reason: 'x');
    });
    addTearDown(h.dispose);
    h.online = false;
    await h.db.nestsDao.saveNest(_nest(), now: DateTime.utc(2026, 6, 15, 9));

    await h.service.syncNow();

    expect(h.phases.last, SyncPhase.idle);
    expect(await h.db.outboxDao.count(), 1);
    expect(h.service.retryScheduled, isTrue);
  });

  test('offline failures do not grow the backoff', () async {
    final h = _Harness((h, options) async {
      throw DioException.connectionError(requestOptions: options, reason: 'x');
    });
    addTearDown(h.dispose);
    h.online = false;
    await h.db.nestsDao.saveNest(_nest(), now: DateTime.utc(2026, 6, 15, 9));

    await h.service.syncNow();
    await h.service.syncNow();
    await h.service.syncNow();

    expect(h.delays, everyElement(const Duration(seconds: 5)));
  });

  test('a new trigger after reconnecting restarts the backoff from the base delay', () async {
    final h = _Harness((h, options) async => (status: 500, body: _problem(500, 'internal')));
    addTearDown(h.dispose);
    await h.db.nestsDao.saveNest(_nest(), now: DateTime.utc(2026, 6, 15, 9));

    await h.service.syncNow();
    h.retryActions.last();
    await h.service.settled;
    expect(h.delays, [const Duration(seconds: 5), const Duration(seconds: 10)]);
    h.retryActions.last();
    await h.service.settled;
    expect(h.delays.last, const Duration(seconds: 20));
    expect(h.service.retryScheduled, isTrue);

    await h.service.syncNow();
    expect(h.delays.last, const Duration(seconds: 5));
  });

  test('nothing is sent when the session cannot sync', () async {
    final h = _Harness((h, options) async => _emptyPull());
    addTearDown(h.dispose);
    h.allowed = false;
    await h.service.syncNow();
    expect(h.adapter.requests, isEmpty);
  });

  test('an unexpected error releases the syncing phase and schedules a retry', () async {
    final h = _Harness((h, options) async => (
          status: 200,
          body: {'results': 5},
        ));
    addTearDown(h.dispose);
    await h.db.nestsDao.saveNest(_nest(), now: DateTime.utc(2026, 6, 15, 9));

    await h.service.syncNow();

    expect(h.phases.last, SyncPhase.failed);
    expect(h.service.retryScheduled, isTrue);
  });

  test('concurrent triggers share one run and replay once', () async {
    final h = _Harness((h, options) async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return options.uri.path.endsWith('/sync/pull')
          ? _emptyPull()
          : (status: 200, body: {'results': <Object?>[]});
    });
    addTearDown(h.dispose);
    final first = h.service.syncNow();
    final second = h.service.syncNow();
    await Future.wait([first, second]);
    expect(h.requestsTo('/sync/pull').length, 2);
  });

  test('a push result with fewer events does not erase the local nest history', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'nest',
                'id': _nestId,
                'status': 'applied',
                'server_record': {
                  ..._nestJson(),
                  'status_history': [
                    {
                      'id': 's1',
                      'from_status': null,
                      'to_status': 'marked',
                      'changed_at': '2026-06-16T08:00:00Z',
                    },
                  ],
                },
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    final now = DateTime.utc(2026, 6, 15, 9);
    await h.db.nestsDao.saveNest(
      _nest().copyWith(
        statusHistory: const Value(
          '[{"id":"l1","from_status":null,"to_status":"suspected","changed_at":"2026-06-15T08:00:00Z"},'
          '{"id":"l2","from_status":"suspected","to_status":"marked","changed_at":"2026-06-15T09:00:00Z"}]',
        ),
      ),
      now: now,
    );

    await h.service.syncNow();

    final history = (await h.db.nestsDao.nestById(_nestId))!.statusHistory;
    expect(history, contains('"l1"'));
    expect(history, contains('"l2"'));
    expect(history, isNot(contains('"s1"')));
  });
  test('field days created offline are pushed, then replaced by the server record', () async {
    Map<String, dynamic>? pushed;
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        final body = options.data as Map<String, dynamic>;
        pushed = (body['field_days'] as List).single as Map<String, dynamic>;
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'field_day',
                'id': _dayId,
                'status': 'applied',
                'server_record': _fieldDayRecord(staff: true, sectorId: _sectorId),
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    final now = DateTime.utc(2026, 6, 15, 9);
    await h.db.fieldDaysDao.saveLocal(_fieldDay(), now: now);
    expect(await h.db.outboxDao.count(), 1);

    await h.service.syncNow();

    expect(pushed!['day'], '2026-06-14');
    expect(pushed!['km'], 52);
    expect(pushed!['duration_min'], 270);
    expect(pushed!['mode'], 'car');
    expect(pushed!['sector_id'], isNull);
    expect(pushed!['notes'], 'Prospection');
    expect(await h.db.outboxDao.count(), 0);
    final row = (await h.db.fieldDaysDao.byId(_dayId))!;
    expect(row.staff, isTrue);
    expect(row.sectorId, _sectorId);
    expect(row.syncError, isNull);
  });

  test('a field_day_exists refusal keeps the local row with its error', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'field_day',
                'id': _dayId,
                'status': 'invalid',
                'error': _problem(409, 'field_day_exists'),
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.fieldDaysDao.saveLocal(_fieldDay(), now: DateTime.utc(2026, 6, 15, 9));

    await h.service.syncNow();

    expect(await h.db.outboxDao.count(), 0);
    final row = (await h.db.fieldDaysDao.byId(_dayId))!;
    expect(row.syncError, fieldDayExistsCode);
    expect(row.km, 52);
    expect(row.deletedAt, isNull);
  });

  test('an outside_territory refusal keeps the local row with its code', () async {
    final h = _Harness((h, options) async {
      if (options.uri.path.endsWith('/sync/push')) {
        return (
          status: 200,
          body: {
            'results': [
              {
                'entity': 'field_day',
                'id': _dayId,
                'status': 'invalid',
                'error': {
                  ..._problem(422, 'outside_territory'),
                  'detail': 'Hors du territoire suivi : Meurthe-et-Moselle, Meuse, Vosges',
                },
              },
            ],
          },
        );
      }
      return _emptyPull();
    });
    addTearDown(h.dispose);
    await h.db.fieldDaysDao.saveLocal(_fieldDay(), now: DateTime.utc(2026, 6, 15, 9));

    await h.service.syncNow();

    expect(await h.db.outboxDao.count(), 0);
    final row = (await h.db.fieldDaysDao.byId(_dayId))!;
    expect(row.syncError, outsideTerritoryCode);
    expect(row.deletedAt, isNull);
  });

  test('pull applies field days and keeps pending local edits', () async {
    final h = _Harness((h, options) async {
      return (
        status: 200,
        body: {
          'observations': <Object?>[],
          'nests': <Object?>[],
          'nest_visits': <Object?>[],
          'nest_chicks': <Object?>[],
          'field_days': [
            _fieldDayRecord(km: 40),
            _fieldDayRecord(id: _otherDayId, day: '2026-06-10', km: 30, mode: 'carpool_passenger'),
          ],
          'next_cursor': 'c2',
          'has_more': false,
        },
      );
    });
    addTearDown(h.dispose);

    await h.service.syncNow();

    final rows = await h.db.fieldDaysDao.watchLive().first;
    expect(rows.map((r) => r.day), ['2026-06-14', '2026-06-10']);
    expect(rows.first.km, 40);
    expect(rows.last.countedKm, 0);
    expect(await h.db.kvDao.syncValue(pullCursorKey), 'c2');
  });

}

Map<String, Object?> _nestJson() => {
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
      'protection_method': 'NON',
      'location_precision': 'exact',
    };

const _dayId = '018f1111-0000-7000-8000-000000000010';
const _otherDayId = '018f1111-0000-7000-8000-000000000011';
const _sectorId = '018f1111-0000-7000-8000-000000000012';

FieldDaysCompanion _fieldDay() {
  return FieldDaysCompanion(
    id: const Value(_dayId),
    authorId: const Value('user-1'),
    day: const Value('2026-06-14'),
    km: const Value(52),
    durationMin: const Value(270),
    mode: const Value('car'),
    notes: const Value('Prospection'),
    countedKm: const Value(52),
    createdAt: Value(_t0),
    updatedAt: Value(_t0),
  );
}

Map<String, Object?> _fieldDayRecord({
  String id = _dayId,
  String day = '2026-06-14',
  int km = 52,
  String mode = 'car',
  bool staff = false,
  String? sectorId,
}) {
  return {
    'id': id,
    'author_id': 'user-1',
    'author_pseudonym': 'obs_alice',
    'created_at': _t0.toIso8601String(),
    'updated_at': _t0.toIso8601String(),
    'deleted_at': null,
    'day': day,
    'km': km,
    'duration_min': 270,
    'mode': mode,
    'sector_id': sectorId,
    'notes': 'Prospection',
    'staff': staff,
    'counted_km': mode == 'carpool_passenger' ? 0 : km,
    'updated_by': 'user-1',
  };
}
