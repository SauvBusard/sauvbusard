import 'dart:convert';
import 'dart:typed_data';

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

  Future<T> patch<T>(String path, T Function(dynamic data) parse, {Object? body}) {
    return _call(() => dio.patch<dynamic>(path, data: body), parse);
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

  Future<({TokenPair pair, List<String> recoveryCodes})> register({
    required String pseudonym,
    required String password,
    required String policyVersion,
    required String termsVersion,
    required String firstName,
    required String lastName,
    required String email,
    String? displayName,
    String? note,
  }) {
    return post(
      '/auth/register',
      (d) {
        final json = d as Map<String, dynamic>;
        return (
          pair: TokenPair.fromJson(json),
          recoveryCodes: _codes(json['recovery_codes']),
        );
      },
      anonymous: true,
      body: {
        'pseudonym': pseudonym,
        'password': password,
        'accepted_privacy_policy_version': policyVersion,
        'accepted_terms_version': termsVersion,
        'first_name': firstName,
        'last_name': lastName,
        'email': email,
        if (displayName != null && displayName.isNotEmpty)
          'display_name': displayName,
        if (note != null && note.isNotEmpty) 'registration_note': note,
      },
    );
  }

  List<String> _codes(dynamic raw) => [
        for (final c in (raw as List<dynamic>? ?? const [])) c as String,
      ];

  Future<LoginOutcome> login({required String login, required String password}) {
    return post(
      '/auth/login',
      (d) => LoginOutcome.fromJson(d as Map<String, dynamic>),
      anonymous: true,
      body: {'login': login, 'password': password, 'session': 'app'},
    );
  }

  Future<TokenPair> loginMfa({required String mfaToken, required String code}) {
    return post(
      '/auth/login/mfa',
      (d) => TokenPair.fromJson(d as Map<String, dynamic>),
      anonymous: true,
      body: {'mfa_token': mfaToken, 'code': code},
    );
  }

  Future<LoginOutcome> recover({
    required String login,
    required String code,
    required String newPassword,
  }) {
    return post(
      '/auth/recover',
      (d) => LoginOutcome.fromJson(d as Map<String, dynamic>),
      anonymous: true,
      body: {
        'login': login,
        'code': code,
        'new_password': newPassword,
        'session': 'app',
      },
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

  Future<Me> updateMe(Map<String, dynamic> patch) async {
    final response = await _call(
      () => dio.patch<dynamic>('/me', data: patch),
      (d) => Me.fromJson(d as Map<String, dynamic>),
    );
    return response;
  }

  Future<Me> resubmitRegistration({
    required String firstName,
    required String lastName,
    required String email,
    String? pseudonym,
    String? displayName,
    String? note,
  }) {
    return post(
      '/me/registration',
      (d) => Me.fromJson(d as Map<String, dynamic>),
      body: {
        'first_name': firstName,
        'last_name': lastName,
        'email': email,
        'pseudonym': ?pseudonym,
        'display_name': (displayName == null || displayName.isEmpty) ? null : displayName,
        'registration_note': (note == null || note.isEmpty) ? null : note,
      },
    );
  }

  Future<void> giveConsent(String version) {
    return post(
      '/me/consents',
      (_) {},
      body: {'privacy_policy_version': version},
    );
  }

  Future<void> acceptTerms(String version) {
    return post('/me/terms', (_) {}, body: {'accepted_terms_version': version});
  }

  Map<String, dynamic> _confirm(String password, String? code) => {
        'password': password,
        if (code != null && code.isNotEmpty) 'code': code,
      };

  Future<TotpSetup> setupTotp({required String password}) => post(
        '/me/2fa/setup',
        (d) => TotpSetup.fromJson(d as Map<String, dynamic>),
        body: _confirm(password, null),
      );

  Future<List<String>> enableTotp(String code) => post(
        '/me/2fa/enable',
        (d) => _codes((d as Map<String, dynamic>)['recovery_codes']),
        body: {'code': code},
      );

  Future<void> disableTotp({required String password, required String code}) =>
      post('/me/2fa/disable', (_) {}, body: _confirm(password, code));

  Future<List<String>> regenerateRecoveryCodes({
    required String password,
    String? code,
  }) => post(
        '/me/recovery-codes',
        (d) => _codes((d as Map<String, dynamic>)['recovery_codes']),
        body: _confirm(password, code),
      );

  Future<List<SecurityEvent>> securityEvents() => get(
        '/me/security-events',
        (d) => [
          for (final e in d is List<dynamic> ? d : const <dynamic>[])
            SecurityEvent.fromJson(e as Map<String, dynamic>),
        ],
      );

  Future<DateTime> requestDeletion({
    required String password,
    String? code,
    required bool deleteContent,
    required bool immediate,
  }) async {
    final response = await _call<Object?>(
      () => dio.delete<dynamic>(
        '/me',
        data: {
          ..._confirm(password, code),
          'observations': deleteContent ? 'delete' : 'anonymise',
          'immediate': immediate,
        },
      ),
      (d) => d is Map<String, dynamic> ? d['deletion_due_at'] as String? : null,
    );
    return DateTime.tryParse(response as String? ?? '') ?? DateTime.now();
  }

  Future<void> confirmDeletion({required String password, String? code}) =>
      post('/me/deletion/confirm', (_) {}, body: _confirm(password, code));

  Future<Me> cancelDeletion() => post(
        '/me/deletion/cancel',
        (d) => Me.fromJson(d as Map<String, dynamic>),
      );

  Future<List<BlockedUser>> blocks() => get(
        '/me/blocks',
        (d) => [
          for (final b in d as List<dynamic>)
            BlockedUser.fromJson(b as Map<String, dynamic>),
        ],
      );

  Future<MyReportPage> myReports({String? cursor, int limit = 50}) => get(
        '/me/reports',
        (d) => MyReportPage.fromJson(d as Map<String, dynamic>),
        query: {'cursor': ?cursor, 'limit': limit},
      );

  Future<void> unblock(String userId) =>
      delete('/me/blocks/$userId', (_) {});

  Future<ApiVideo> createVideoUpload(FormData form) => post(
        '/videos',
        (d) => ApiVideo.fromJson(d as Map<String, dynamic>),
        body: form,
      );

  Future<ApiVideo> uploadVideoChunk({
    required String id,
    required int start,
    required int total,
    required Uint8List bytes,
  }) {
    final end = start + bytes.length - 1;
    return _call(
      () => dio.put<dynamic>(
        '/videos/$id/content',
        data: bytes,
        options: Options(
          contentType: 'application/octet-stream',
          headers: {'Content-Range': 'bytes $start-$end/$total'},
        ),
      ),
      (d) => ApiVideo.fromJson(d as Map<String, dynamic>),
    );
  }

  Future<ApiVideo> getVideo(String id) => get(
        '/videos/$id',
        (d) => ApiVideo.fromJson(d as Map<String, dynamic>),
      );

  Future<void> deleteVideo(String id) => delete('/videos/$id', (_) {});

  Future<void> deletePhoto(String id) => delete('/photos/$id', (_) {});

  Future<TrashPage> myTrash({String? cursor, int limit = 100}) => get(
        '/me/trash',
        (d) => TrashPage.fromJson(d as Map<String, dynamic>),
        query: {'cursor': ?cursor, 'limit': limit},
      );

  Future<void> restoreFromTrash(TrashType type, String id) =>
      post('/trash/${type.wire}/$id/restore', (_) {});

  Future<void> purgeFromTrash(TrashType type, String id) =>
      delete('/trash/${type.wire}/$id', (_) {});

  Future<void> emptyMyTrash() => delete('/me/trash', (_) {});

  Future<MembershipCard> uploadMembershipCard(
    Uint8List jpeg, {
    ProgressCallback? onSendProgress,
    CancelToken? cancelToken,
  }) => _call(
        () => dio.put<dynamic>(
          '/me/membership-card',
          data: FormData.fromMap({
            'file': MultipartFile.fromBytes(
              jpeg,
              filename: 'card.jpg',
              contentType: DioMediaType('image', 'jpeg'),
            ),
          }),
          onSendProgress: onSendProgress,
          cancelToken: cancelToken,
        ),
        (d) => MembershipCard.fromJson(d as Map<String, dynamic>),
      );

  Future<Uint8List> getMyMembershipCard({CancelToken? cancelToken}) =>
      getMembershipCardBytes('/me/membership-card', cancelToken: cancelToken);

  Future<Uint8List> getMembershipCardBytes(
    String path, {
    CancelToken? cancelToken,
    bool retried = false,
  }) async {
    final Response<dynamic> response;
    try {
      response = await dio.get<dynamic>(
        path,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {'Accept': 'image/jpeg, application/problem+json'},
        ),
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      throw apiExceptionFromDio(e);
    } on ApiException {
      rethrow;
    } on Object catch (e) {
      throw ApiException.unexpected(e);
    }
    final status = response.statusCode ?? 0;
    if (status == 401 && !retried && await tokens.refresh() != null) {
      return getMembershipCardBytes(path, cancelToken: cancelToken, retried: true);
    }
    final data = response.data;
    final bytes = data is Uint8List
        ? data
        : data is List<int>
            ? Uint8List.fromList(data)
            : Uint8List(0);
    if (status >= 200 && status < 300) return bytes;
    Object? body;
    try {
      body = jsonDecode(utf8.decode(bytes));
    } on Object {
      body = null;
    }
    throw apiExceptionFromResponse(
      Response<dynamic>(
        requestOptions: response.requestOptions,
        statusCode: status,
        headers: response.headers,
        data: body,
      ),
    );
  }
}
