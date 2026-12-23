import 'package:dio/dio.dart';

import '../auth/token_manager.dart';

const _retriedKey = 'busard_retried';
const _anonymousKey = 'busard_anonymous';
const _credentialCodes = {'invalid_credentials', 'mfa_invalid', 'mfa_locked'};

class AuthInterceptor extends Interceptor {
  AuthInterceptor({required this.tokens, required this.dio});

  final TokenManager tokens;
  final Dio dio;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[_anonymousKey] == true) {
      handler.next(options);
      return;
    }
    var token = tokens.accessToken;
    if (token == null && await tokens.hasRefreshToken()) {
      try {
        token = await tokens.refresh();
      } on Object catch (e) {
        handler.reject(
          DioException(
            requestOptions: options,
            error: e,
            type: DioExceptionType.connectionError,
          ),
        );
        return;
      }
    }
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) async {
    final options = response.requestOptions;
    final data = response.data;
    final code = data is Map<String, dynamic> ? data['code'] : null;
    final unauthorized = response.statusCode == 401 &&
        !_credentialCodes.contains(code) &&
        options.extra[_anonymousKey] != true &&
        options.extra[_retriedKey] != true;
    if (!unauthorized) {
      handler.next(response);
      return;
    }
    try {
      final token = await tokens.refresh();
      if (token == null) {
        handler.next(response);
        return;
      }
      options.extra[_retriedKey] = true;
      options.headers['Authorization'] = 'Bearer $token';
      handler.resolve(await dio.fetch<dynamic>(options));
    } on DioException catch (e) {
      handler.reject(e);
    } on Object {
      handler.reject(
        DioException.connectionError(requestOptions: options, reason: 'refresh'),
      );
    }
  }
}

Options anonymousOptions() => Options(extra: {_anonymousKey: true});

Options singleAttemptOptions({Duration? sendTimeout}) =>
    Options(extra: {_retriedKey: true}, sendTimeout: sendTimeout);
