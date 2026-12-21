import 'package:dio/dio.dart';

class OfflineHttpClient extends Interceptor {
  bool offline = false;
  final List<({String path, int status})> _failures = [];

  void failNext(String path, int status) {
    _failures.add((path: path, status: status));
  }

  void clearFailures() => _failures.clear();

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (offline) {
      handler.reject(
        DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        ),
      );
      return;
    }
    final index = _failures.indexWhere((f) => options.uri.path.endsWith(f.path));
    if (index >= 0) {
      final failure = _failures.removeAt(index);
      handler.resolve(
        Response<dynamic>(
          requestOptions: options,
          statusCode: failure.status,
          data: <String, dynamic>{
            'type': 'about:blank',
            'title': 'Injected failure',
            'status': failure.status,
            'code': 'internal',
          },
        ),
      );
      return;
    }
    handler.next(options);
  }
}
