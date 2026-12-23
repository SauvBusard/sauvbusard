import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

class AppLog {
  AppLog({this.capacity = 300, DateTime Function()? now})
      : _now = now ?? DateTime.now;

  static final instance = AppLog();

  final int capacity;
  final DateTime Function() _now;
  final _lines = ListQueue<String>();

  List<String> get lines => List.unmodifiable(_lines);

  String get text => _lines.join('\n');

  void add(String level, String message) {
    final t = _now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.${t.millisecond.toString().padLeft(3, '0')}';
    for (final part in message.split('\n')) {
      if (part.trim().isEmpty) continue;
      _lines.addLast('$stamp $level $part');
      while (_lines.length > capacity) {
        _lines.removeFirst();
      }
    }
  }

  void clear() => _lines.clear();
}

bool _installed = false;

void installAppLog() {
  if (_installed) return;
  _installed = true;
  final log = AppLog.instance;
  final previousFlutter = FlutterError.onError;
  FlutterError.onError = (details) {
    log.add('E', details.exceptionAsString());
    previousFlutter?.call(details);
  };
  final previousPlatform = PlatformDispatcher.instance.onError;
  PlatformDispatcher.instance.onError = (error, stack) {
    log.add('E', error.toString());
    return previousPlatform?.call(error, stack) ?? false;
  };
  final previousPrint = debugPrint;
  debugPrint = (message, {wrapWidth}) {
    if (message != null) log.add('D', message);
    previousPrint(message, wrapWidth: wrapWidth);
  };
}

final _uuidSegment = RegExp(
  r'/[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}(?=/|$)',
);
final _numberSegment = RegExp(r'/\d+(?=/|$)');

String routeTemplate(String path) => path
    .replaceAll(_uuidSegment, '/{id}')
    .replaceAll(_numberSegment, '/{id}');

class AppLogInterceptor extends Interceptor {
  AppLogInterceptor([AppLog? log]) : _log = log ?? AppLog.instance;

  final AppLog _log;
  static const _startKey = 'app_log_start';

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra[_startKey] = DateTime.now().millisecondsSinceEpoch;
    handler.next(options);
  }

  void _record(RequestOptions options, int? status) {
    final start = options.extra[_startKey] as int?;
    final ms = start == null ? 0 : DateTime.now().millisecondsSinceEpoch - start;
    final level = status == null || status >= 500
        ? 'E'
        : status >= 400
        ? 'W'
        : 'I';
    _log.add(
      level,
      'HTTP ${options.method} ${routeTemplate(options.uri.path)} ${status ?? 'réseau'} $ms ms',
    );
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _record(response.requestOptions, response.statusCode);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _record(err.requestOptions, err.response?.statusCode);
    handler.next(err);
  }
}
