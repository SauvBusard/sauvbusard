import 'dart:collection';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

final _colour = RegExp(
  r'#[0-9A-Fa-f]{3,8}\b|(?:rgba?|hsla?|RGBA?|HSLA?)\([^)]*\)',
);
final _number = RegExp(r'[0-9]+');

final _duration = RegExp(r'\b[0-9]+ ms\b');
final _request = RegExp(
  r'\b(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS) \S+ (?:[0-9]{3}|réseau)',
);

String similarityKey(String line) {
  final s = line.replaceAll(_duration, '0 ms').replaceAll(_colour, '#');
  String numbers(String t) => t.replaceAll(_number, '0');
  final m = _request.firstMatch(s);
  if (m == null) return numbers(s);
  return numbers(s.substring(0, m.start)) + m[0]! + numbers(s.substring(m.end));
}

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
      final body = '$level $part';
      final key = similarityKey(body);
      if (_lines.isNotEmpty && key == _lastKey) {
        _repeats += 1;
        final previous = _lines.removeLast().replaceFirst(_counter, '');
        _lines.addLast('$previous (×$_repeats)');
        continue;
      }
      _lastKey = key;
      _repeats = 1;
      _lines.addLast('$stamp $body');
      while (_lines.length > capacity) {
        _lines.removeFirst();
      }
    }
  }

  static final _counter = RegExp(r' \(×\d+\)$');
  String _lastKey = '';
  int _repeats = 1;

  void clear() {
    _lines.clear();
    _lastKey = '';
    _repeats = 1;
  }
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

String routeTemplate(String path) =>
    path.replaceAll(_uuidSegment, '/{id}').replaceAll(_numberSegment, '/{id}');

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
    final ms = start == null
        ? 0
        : DateTime.now().millisecondsSinceEpoch - start;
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
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _record(response.requestOptions, response.statusCode);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _record(err.requestOptions, err.response?.statusCode);
    handler.next(err);
  }
}
