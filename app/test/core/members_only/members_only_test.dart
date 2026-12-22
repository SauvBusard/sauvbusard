import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/api/auth_interceptor.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/device/file_sharer.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/features/map/map_providers.dart';
import 'package:sauvbusard/features/stats/stats_models.dart';
import 'package:sauvbusard/features/stats/stats_repository.dart';

import '../../features/auth/auth_support.dart';
import '../../features/map/map_test_support.dart' show observationJson;
import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';

Reply _problem403(String code) => problem(403, code);

class _Stack {
  _Stack(this.db, this.handler, {SessionState? session}) {
    adapter = FakeAdapter(handler);
    final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
    final tokens = TokenManager(
      store: MemoryTokenStore(),
      refreshDio: buildDio('http://test/api/v1')
        ..httpClientAdapter = FakeAdapter((_) async => problem(401, 'refresh_invalid')),
    );
    dio.interceptors.add(AuthInterceptor(tokens: tokens, dio: dio));
    final overrides = <Override>[
      ...testOverrides(db, session: session ?? const SessionSignedIn(testUser)),
      dioProvider.overrideWithValue(dio),
      tokenManagerProvider.overrideWithValue(tokens),
    ];
    container = ProviderContainer(overrides: overrides);
    tokensReady = tokens.setTokens(
      const TokenPair(accessToken: 'member-access', refreshToken: 'r', expiresIn: 900),
    );
  }

  final AppDatabase db;
  final FakeHandler handler;
  late final FakeAdapter adapter;
  late final ProviderContainer container;
  late final Future<void> tokensReady;

  Iterable<RequestOptions> to(String prefix) =>
      adapter.requests.where((r) => r.path.startsWith(prefix));
}

Reply _members(RequestOptions o) {
  switch (o.path) {
    case '/stats/summary':
      return ok({'year': 2026, 'species': <Object>[], 'totals': {'species': null}});
    case '/stats/effort':
      return ok({'months': <Object>[], 'totals': {}});
    case '/observations':
    case '/nests':
      return ok({'items': <Object>[], 'next_cursor': null});
    case '/sectors':
      return ok({'type': 'FeatureCollection', 'features': <Object>[]});
    case '/exports/observations.csv':
      return ok('id\n1\n');
    case '/me':
      return ok(userJson());
  }
  if (o.path.startsWith('/stats/')) return ok(<Object>[]);
  return problem(404, 'not_found');
}

Future<void> _seedCommunity(AppDatabase db, DateTime now) async {
  await db.into(db.publicObservationsCache).insert(
        PublicObservationsCacheCompanion.insert(id: 'o1', json: '{}', fetchedAt: now),
      );
  await db.into(db.publicNestsCache).insert(
        PublicNestsCacheCompanion.insert(id: 'n1', json: '{}', fetchedAt: now),
      );
  await db.kvDao.putStatsCache('stats:/stats/summary?', '{}', now);
  await db.kvDao.putReferenceCache(sectorsCacheKey, '{}', now);
  await db.kvDao.putReferenceCache('reference', '{}', now);
}

Future<Map<String, int>> _counts(AppDatabase db) async => {
      'observations': (await db.select(db.publicObservationsCache).get()).length,
      'nests': (await db.select(db.publicNestsCache).get()).length,
      'stats': (await db.select(db.statsCache).get()).length,
      'sectors': (await db.kvDao.referenceCacheEntry(sectorsCacheKey)) == null ? 0 : 1,
      'reference': (await db.kvDao.referenceCacheEntry('reference')) == null ? 0 : 1,
    };

class _PurgeSpy extends FakeFileSharer {
  _PurgeSpy() : super(null);

  int purges = 0;

  @override
  Future<void> purge() async => purges++;
}

void main() {
  late AppDatabase db;
  final now = DateTime.utc(2026, 12, 22, 10);

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  group('members-only routes are authenticated', () {
    test('statistics and the map send the member bearer token', () async {
      final s = _Stack(db, (o) async => _members(o));
      addTearDown(s.container.dispose);
      await s.tokensReady;

      await s.container.read(statsBundleProvider.future);
      await s.container.read(remoteMapProvider.future);

      final calls = [...s.to('/stats/'), ...s.to('/sectors')];
      expect(calls.map((r) => r.path).toSet(), containsAll(['/stats/summary', '/sectors']));
      for (final r in calls) {
        expect(r.headers['Authorization'], 'Bearer member-access', reason: r.path);
      }
    });

    test('the CSV exports are authenticated too', () async {
      final s = _Stack(db, (o) async => _members(o));
      addTearDown(s.container.dispose);
      await s.tokensReady;
      await s.container.read(apiClientProvider).get(
            '/exports/observations.csv',
            (d) => d,
            query: exportQuery(const StatsFilters(), dated: true),
          );
      expect(
        s.to('/exports/').single.headers['Authorization'],
        'Bearer member-access',
      );
    });
  });

  group('403 from a members-only route', () {
    for (final code in [
      'account_pending',
      'account_rejected',
      'account_suspended',
      'account_deletion_pending',
    ]) {
      test('$code clears the cached community data and does not serve it', () async {
        await _seedCommunity(db, now);
        final s = _Stack(db, (o) async {
          if (o.path == '/me') return ok(userJson(status: 'pending'));
          return _problem403(code);
        });
        addTearDown(s.container.dispose);
        await s.tokensReady;

        await expectLater(
          s.container.read(statsBundleProvider.future),
          throwsA(predicate(isMembershipDenial)),
        );
        expect(await _counts(db), {
          'observations': 0,
          'nests': 0,
          'stats': 0,
          'sectors': 0,
          'reference': 1,
        });
      });
    }

    test('the map keeps no community data after a 403', () async {
      await _seedCommunity(db, now);
      final s = _Stack(db, (o) async {
        if (o.path == '/me') return ok(userJson());
        return _problem403('account_suspended');
      });
      addTearDown(s.container.dispose);
      await s.tokensReady;
      await expectLater(
        s.container.read(remoteMapProvider.future),
        throwsA(predicate(isMembershipDenial)),
      );
      expect((await _counts(db))['observations'], 0);
      expect((await _counts(db))['sectors'], 0);
    });

    test('an offline failure still serves the member cache', () async {
      await db.into(db.publicObservationsCache).insertOnConflictUpdate(
            PublicObservationsCacheCompanion.insert(
              id: 'o1',
              json: jsonEncode(observationJson('o1', lat: 48.7, lon: 5.9)),
              fetchedAt: now,
            ),
          );
      final s = _Stack(db, (o) async => throw DioException.connectionError(
            requestOptions: o,
            reason: 'offline',
          ));
      addTearDown(s.container.dispose);
      await s.tokensReady;
      final map = await s.container.read(remoteMapProvider.future);
      expect(map.fromCache, isTrue);
      expect((await _counts(db))['observations'], 1);
    });

    test('a 401 is not a membership denial', () {
      expect(isMembershipDenial(const ApiException.problem(Problem(status: 401, code: 'unauthorized'))), isFalse);
      expect(isMembershipDenial(const ApiException.problem(Problem(status: 403, code: 'forbidden'))), isFalse);
      expect(isMembershipDenial(const ApiException.network()), isFalse);
    });
  });

  group('cache lifecycle', () {
    test('wipeCommunityCache keeps the member own data and the public reference', () async {
      await _seedCommunity(db, now);
      await db.wipeCommunityCache();
      expect(await _counts(db), {
        'observations': 0,
        'nests': 0,
        'stats': 0,
        'sectors': 0,
        'reference': 1,
      });
    });

    test('logout clears community caches even when observations are still queued', () async {
      await _seedCommunity(db, now);
      await db.into(db.outbox).insert(
            OutboxCompanion.insert(
              entity: 'observation',
              entityId: 'local-1',
              queuedAt: now,
            ),
          );
      final spy = _PurgeSpy();
      final container = ProviderContainer(
        overrides: [
          ...testOverrides(db),
          fileSharerProvider.overrideWithValue(spy),
          dioProvider.overrideWithValue(
            buildDio('http://test/api/v1')..httpClientAdapter = FakeAdapter((o) async => ok({})),
          ),
        ],
      );
      addTearDown(container.dispose);

      await container.read(sessionProvider.notifier).logout();

      expect(container.read(sessionProvider), isA<SessionSignedOut>());
      expect(await _counts(db), {
        'observations': 0,
        'nests': 0,
        'stats': 0,
        'sectors': 0,
        'reference': 1,
      });
      expect(await db.outboxDao.count(), 1);
      expect(spy.purges, greaterThan(0));
    });

    test('switching account wipes every cached row before the new member sees data', () async {
      await _seedCommunity(db, now);
      await db.kvDao.setPref('owner_id', 'someone-else');
      final container = ProviderContainer(
        overrides: [
          ...testOverrides(db),
          dioProvider.overrideWithValue(
            buildDio('http://test/api/v1')
              ..httpClientAdapter = FakeAdapter(
                (o) async => ok({
                  'access_token': 'a',
                  'refresh_token': 'r',
                  'expires_in': 900,
                  'user': userJson(),
                }),
              ),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(sessionProvider.notifier).login(login: 'obs_alice', password: 'x');
      expect(await _counts(db), {
        'observations': 0,
        'nests': 0,
        'stats': 0,
        'sectors': 0,
        'reference': 1,
      });
    });

    test('an account that stops being active loses its cache', () async {
      await _seedCommunity(db, now);
      final container = ProviderContainer(
        overrides: [
          ...testOverrides(db),
          dioProvider.overrideWithValue(
            buildDio('http://test/api/v1')
              ..httpClientAdapter = FakeAdapter((o) async => ok(userJson(status: 'suspended'))),
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(sessionProvider.notifier).refreshMe();
      expect(container.read(sessionProvider), isA<SessionBlocked>());
      expect((await _counts(db))['stats'], 0);
      expect((await _counts(db))['observations'], 0);
    });
  });

  group('shared export files', () {
    test('purge removes the shared exports folder', () async {
      final tmp = await Directory.systemTemp.createTemp('sb_share');
      addTearDown(() => tmp.delete(recursive: true));
      final sharer = SharePlusFileSharer(tempDir: () async => tmp);
      final dir = Directory('${tmp.path}/sb_exports')..createSync();
      File('${dir.path}/observations.csv').writeAsBytesSync(Uint8List.fromList([49]));
      await sharer.purge();
      expect(dir.existsSync(), isFalse);
      await sharer.purge();
    });
  });
}
