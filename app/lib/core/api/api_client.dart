import 'package:dio/dio.dart';

import '../auth/token_manager.dart';
import 'auth_interceptor.dart';
import 'models.dart';
import 'problem.dart';

Dio buildDio(String root) {
  return Dio(
    BaseOptions(
      baseUrl: root,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      sendTimeout: const Duration(seconds: 30),
      validateStatus: (_) => true,
      responseType: ResponseType.json,
      headers: {'Accept': 'application/json, application/problem+json'},
    ),
  );
}

class ApiClient {
  ApiClient({required this.dio, required this.tokens});

  final Dio dio;
  final TokenManager tokens;

  Future<T> _call<T>(
    Future<Response<dynamic>> Function() request,
    T Function(dynamic data) parse,
  ) async {
    final Response<dynamic> response;
    try {
      response = await request();
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    } on ApiException {
      rethrow;
    } on Object catch (e) {
      throw ApiException.unexpected(e);
    }
    final status = response.statusCode ?? 0;
    if (status < 200 || status >= 300) throw apiExceptionFromResponse(response);
    return parse(response.data);
  }

  Future<T> get<T>(
    String path,
    T Function(dynamic data) parse, {
    Map<String, dynamic>? query,
    bool anonymous = false,
  }) {
    return _call(
      () => dio.get<dynamic>(
        path,
        queryParameters: query,
        options: anonymous ? anonymousOptions() : null,
      ),
      parse,
    );
  }

  Future<T> post<T>(
    String path,
    T Function(dynamic data) parse, {
    Object? body,
    bool anonymous = false,
  }) {
    return _call(
      () => dio.post<dynamic>(
        path,
        data: body,
        options: anonymous ? anonymousOptions() : null,
      ),
      parse,
    );
  }

  Future<T> put<T>(String path, T Function(dynamic data) parse, {Object? body}) {
    return _call(() => dio.put<dynamic>(path, data: body), parse);
  }

  Future<T> delete<T>(
    String path,
    T Function(dynamic data) parse, {
    Object? body,
  }) {
    return _call(() => dio.delete<dynamic>(path, data: body), parse);
  }

  Future<Map<String, dynamic>> getReferenceJson() =>
      get('/reference', (d) => d as Map<String, dynamic>, anonymous: true);

  Future<Reference> getReference() async =>
      Reference.fromJson(await getReferenceJson());

  Future<TokenPair> register({
    required String email,
    required String pseudonym,
    required String password,
    required String policyVersion,
    String? displayName,
  }) {
    return post(
      '/auth/register',
      (d) => TokenPair.fromJson(d as Map<String, dynamic>),
      anonymous: true,
      body: {
        'email': email,
        'pseudonym': pseudonym,
        'password': password,
        'accepted_privacy_policy_version': policyVersion,
        if (displayName != null && displayName.isNotEmpty)
          'display_name': displayName,
      },
    );
  }

  Future<TokenPair> login({required String email, required String password}) {
    return post(
      '/auth/login',
      (d) => TokenPair.fromJson(d as Map<String, dynamic>),
      anonymous: true,
      body: {'email': email, 'password': password},
    );
  }

  Future<void> logout(String refreshToken) {
    return post(
      '/auth/logout',
      (_) {},
      anonymous: true,
      body: {'refresh_token': refreshToken},
    );
  }

  Future<Me> getMe() => get('/me', (d) => Me.fromJson(d as Map<String, dynamic>));

  Future<void> giveConsent(String version) {
    return post(
      '/me/consents',
      (_) {},
      body: {'privacy_policy_version': version},
    );
  }
}
