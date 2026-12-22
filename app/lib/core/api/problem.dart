import 'package:dio/dio.dart';

class FieldError {
  const FieldError({required this.field, required this.message});

  factory FieldError.fromJson(Map<String, dynamic> json) => FieldError(
        field: json['field'] as String? ?? '',
        message: json['message'] as String? ?? '',
      );

  final String field;
  final String message;
}

class Problem {
  const Problem({
    required this.status,
    required this.code,
    this.title = '',
    this.detail,
    this.errors = const [],
    this.serverRecord,
    this.uploadOffset,
  });

  factory Problem.fromJson(Map<String, dynamic> json) => Problem(
        status: (json['status'] as num?)?.toInt() ?? 0,
        code: json['code'] as String? ?? 'internal',
        title: json['title'] as String? ?? '',
        detail: json['detail'] as String?,
        errors: [
          for (final e in (json['errors'] as List<dynamic>? ?? const []))
            FieldError.fromJson(e as Map<String, dynamic>),
        ],
        serverRecord: json['server_record'] as Map<String, dynamic>?,
      );

  final int status;
  final String code;
  final String title;
  final String? detail;
  final List<FieldError> errors;
  final Map<String, dynamic>? serverRecord;
  final int? uploadOffset;

  Problem withUploadOffset(int? offset) => Problem(
    status: status,
    code: code,
    title: title,
    detail: detail,
    errors: errors,
    serverRecord: serverRecord,
    uploadOffset: offset,
  );
}

enum ApiFailureKind { network, problem, unexpected }

class ApiException implements Exception {
  const ApiException.network([this.cause])
      : kind = ApiFailureKind.network,
        problem = null;

  const ApiException.problem(Problem this.problem)
      : kind = ApiFailureKind.problem,
        cause = null;

  const ApiException.unexpected([this.cause])
      : kind = ApiFailureKind.unexpected,
        problem = null;

  final ApiFailureKind kind;
  final Problem? problem;
  final Object? cause;

  String? get code => problem?.code;
  int? get status => problem?.status;
  bool get isNetwork => kind == ApiFailureKind.network;

  @override
  String toString() => 'ApiException($kind, ${problem?.code}, $cause)';
}

ApiException apiExceptionFromResponse(Response<dynamic> response) {
  final data = response.data;
  if (data is Map<String, dynamic> && data['code'] is String) {
    final offset = int.tryParse(response.headers.value('upload-offset') ?? '');
    return ApiException.problem(
      Problem.fromJson(data).withUploadOffset(offset),
    );
  }
  return ApiException.problem(
    Problem(status: response.statusCode ?? 0, code: 'internal'),
  );
}

ApiException apiExceptionFromDio(DioException error) {
  switch (error.type) {
    case DioExceptionType.connectionError:
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return ApiException.network(error);
    case DioExceptionType.badResponse:
      final response = error.response;
      if (response != null) return apiExceptionFromResponse(response);
      return ApiException.unexpected(error);
    default:
      return ApiException.unexpected(error);
  }
}
