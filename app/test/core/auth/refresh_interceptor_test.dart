
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/api/auth_interceptor.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';

import '../../support/fake_adapter.dart';

Map<String, Object?> _tokenPair(String access, String refresh) => {
      'access_token': access,
      'refresh_token': refresh,
      'token_type': 'Bearer',
      'expires_in': 900,
      'user': {
        'id': '018f0000-0000-7000-8000-000000000001',
        'email': 'alice@example.test',
        'pseudonym': 'obs_alice',
        'display_name': null,
        'role': 'observer',
        'locale': 'fr',
        'created_at': '2026-01-01T00:00:00Z',
        'coordinator_sector_ids': <String>[],
        'accepted_privacy_policy_version': '2026-12-01',
        'consent_required': false,
      },
    };

Map<String, Object?> _problem(int status, String code) => {
      'type': 'about:blank',
      'title': code,
      'status': status,
      'code': code,
    };

class _Fixture {
  _Fixture({required this.refreshStatus, this.refreshDelay = Duration.zero}) {
    refreshAdapter = FakeAdapter((options) async {
      refreshCalls++;
      await Future<void>.delayed(refreshDelay);
      if (refreshStatus == 200) {
        return (status: 200, body: _tokenPair('access-new', 'refresh-2'));
      }
      return (status: refreshStatus, body: _problem(refreshStatus, 'refresh_invalid'));
    });
    final refreshDio = buildDio('http://test/api/v1')
      ..httpClientAdapter = refreshAdapter;
    tokens = TokenManager(store: store, refreshDio: refreshDio);
    dio = buildDio('http://test/api/v1');
    dio.httpClientAdapter = FakeAdapter((options) async {
      final auth = options.headers['Authorization'];
      if (auth == 'Bearer access-new') {
        return (status: 200, body: {'ok': true});
      }
      return (status: 401, body: _problem(401, 'token_expired'));
    });
    dio.interceptors.add(AuthInterceptor(tokens: tokens, dio: dio));
    api = ApiClient(dio: dio, tokens: tokens);
  }

  final int refreshStatus;
  final Duration refreshDelay;
  final store = MemoryTokenStore();
  int refreshCalls = 0;
  late final FakeAdapter refreshAdapter;
  late final TokenManager tokens;
  late final Dio dio;
  late final ApiClient api;
}

void main() {
  test('concurrent expired requests share a single refresh', () async {
    final f = _Fixture(
      refreshStatus: 200,
      refreshDelay: const Duration(milliseconds: 50),
    );
    await f.store.writeRefreshToken('refresh-1');

    final results = await Future.wait([
      f.api.get('/me', (d) => d),
      f.api.get('/observations', (d) => d),
      f.api.get('/nests', (d) => d),
    ]);

    expect(results, everyElement(isA<Map<String, dynamic>>()));
    expect(f.refreshCalls, 1);
    expect(await f.store.readRefreshToken(), 'refresh-2');
    expect(f.tokens.accessToken, 'access-new');
  });

  test('an invalid refresh token ends the session and surfaces 401', () async {
    final f = _Fixture(refreshStatus: 401);
    await f.store.writeRefreshToken('refresh-1');
    var lost = 0;
    final sub = f.tokens.sessionLost.listen((_) => lost++);

    await expectLater(
      f.api.get('/me', (d) => d),
      throwsA(
        isA<ApiException>().having((e) => e.status, 'status', 401),
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(lost, 1);
    expect(await f.store.readRefreshToken(), isNull);
    await sub.cancel();
  });

  test('a network failure while refreshing keeps the session', () async {
    final f = _Fixture(refreshStatus: 200);
    await f.store.writeRefreshToken('refresh-1');
    f.tokens.refreshDio.httpClientAdapter = FakeAdapter(
      (options) async => throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      ),
    );

    await expectLater(
      f.api.get('/me', (d) => d),
      throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', true)),
    );
    expect(await f.store.readRefreshToken(), 'refresh-1');
  });

  test('anonymous calls never trigger a refresh', () async {
    final f = _Fixture(refreshStatus: 200);
    await f.store.writeRefreshToken('refresh-1');
    f.dio.httpClientAdapter =
        FakeAdapter((options) async => (status: 200, body: {'ok': true}));

    await f.api.get('/reference', (d) => d, anonymous: true);

    expect(f.refreshCalls, 0);
  });
}
