import 'dart:async';

import 'package:dio/dio.dart';

import '../api/models.dart';
import '../api/problem.dart';
import 'token_store.dart';

class TokenManager {
  TokenManager({required this.store, required this.refreshDio});

  final TokenStore store;
  final Dio refreshDio;
  String? _access;
  Future<String?>? _inFlight;
  final _lost = StreamController<void>.broadcast();

  String? get accessToken => _access;

  Stream<void> get sessionLost => _lost.stream;

  Future<bool> hasRefreshToken() async => (await store.readRefreshToken()) != null;

  Future<void> setTokens(TokenPair pair) async {
    _access = pair.accessToken;
    await store.writeRefreshToken(pair.refreshToken);
  }

  Future<void> clear() async {
    _access = null;
    await store.writeRefreshToken(null);
    await store.writeUserJson(null);
  }

  Future<String?> refresh() {
    return _inFlight ??= _doRefresh().whenComplete(() => _inFlight = null);
  }

  Future<String?> _doRefresh() async {
    final refreshToken = await store.readRefreshToken();
    if (refreshToken == null) return null;
    final Response<dynamic> response;
    try {
      response = await refreshDio.post<dynamic>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    }
    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) {
      final pair = TokenPair.fromJson(response.data as Map<String, dynamic>);
      await setTokens(pair);
      return pair.accessToken;
    }
    if (status == 401) {
      await clear();
      _lost.add(null);
      return null;
    }
    throw apiExceptionFromResponse(response);
  }

  void dispose() => _lost.close();
}
