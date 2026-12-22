import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show FlutterError, FlutterExceptionHandler, debugPrint;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _definedDir = String.fromEnvironment('QA_ARTIFACTS_DIR');

String qaArtifactsDir() {
  if (_definedDir.isNotEmpty) return _definedDir;
  final env = Platform.environment['QA_ARTIFACTS_DIR'];
  if (env != null && env.isNotEmpty) return env;
  return '${Directory.current.path}/../qa/artifacts/local';
}

final List<String> qaFailures = [];
final _waitScale = int.tryParse(Platform.environment['QA_WAIT_SCALE'] ?? '') ?? 1;

Duration qaWait() => Duration(seconds: (qaFailures.isEmpty ? 10 : 3) * _waitScale);

final List<String> qaFrameworkErrors = [];
FlutterExceptionHandler? _previousOnError;

bool _isKnownFrameworkBug(String message) =>
    message.contains('Tried to modify a provider while the widget tree was building');

void qaCaptureFrameworkErrors() {
  _previousOnError ??= FlutterError.onError;
  FlutterError.onError = (details) {
    final message = details.exceptionAsString().split('\n').first;
    qaFrameworkErrors.add(message);
    debugPrint('framework error: ${details.exceptionAsString()}\n${details.stack}');
  };
}

void qaFinish() {
  if (_previousOnError != null) {
    FlutterError.onError = _previousOnError;
    _previousOnError = null;
  }
  if (qaFailures.isEmpty) return;
  final failures = List<String>.of(qaFailures);
  qaFailures.clear();
  throw TestFailure('Étapes en échec : ${failures.join(', ')}');
}

Future<void> qaStep(
  WidgetTester tester,
  String id,
  String title, [
  FutureOr<void> Function()? action,
]) => _run(tester, id, title, action, bug: null);

Future<void> qaBug(
  WidgetTester tester,
  String id,
  String title,
  String bug,
  FutureOr<void> Function() action,
) => _run(tester, id, title, action, bug: bug);

Future<void> qaFrameworkBug(
  WidgetTester tester,
  String id,
  String title,
  String bug,
  FutureOr<void> Function() action,
) => _run(tester, id, title, action, bug: bug, frameworkOnly: true);

Future<void> _run(
  WidgetTester tester,
  String id,
  String title,
  FutureOr<void> Function()? action, {
  required String? bug,
  bool frameworkOnly = false,
}) async {
  final started = DateTime.now();
  Object? error;
  try {
    if (action != null) await action();
  } catch (e) {
    error = e;
  }
  try {
    await tester.pump(const Duration(milliseconds: 50));
  } catch (_) {}
  final captured = List<String>.of(qaFrameworkErrors);
  qaFrameworkErrors.clear();
  final tolerated = !frameworkOnly && captured.isNotEmpty && captured.every(_isKnownFrameworkBug);
  final framework = captured.isEmpty ? null : captured.first;
  var status = 'pass';
  String? message;
  if (frameworkOnly) {
    if (error != null) {
      status = 'fail';
      message = error.toString();
    } else if (framework == null) {
      status = 'fail';
      message = 'bug connu $bug corrigé : retirer qaFrameworkBug';
    } else {
      status = 'skip';
      message = 'bug connu $bug : $framework';
    }
  } else {
    if (framework != null && !tolerated) error ??= 'exception du framework : $framework';
    status = error == null ? 'pass' : 'fail';
    message = error?.toString();
    if (tolerated && error == null) message = 'bug connu sync-phase-in-build : $framework';
  }
  if (bug != null && !frameworkOnly) {
    if (error == null) {
      status = 'fail';
      message = 'bug connu $bug corrigé : retirer qaBug';
    } else {
      status = 'skip';
      message = 'bug connu $bug : ${message!.split('\n').first}';
    }
  }
  final relative = 'app/$id.png';
  try {
    await _capture(tester, '${qaArtifactsDir()}/$relative');
  } catch (_) {}
  final line = jsonEncode({
    'id': id,
    'target': 'app',
    'title': title,
    'status': status,
    'duration_ms': DateTime.now().difference(started).inMilliseconds,
    'screenshot': relative,
    'error': message,
  });
  final dir = Directory('${qaArtifactsDir()}/app')..createSync(recursive: true);
  File('${dir.path}/steps.jsonl')
      .writeAsStringSync('$line\n', mode: FileMode.append);
  if (status == 'fail') qaFailures.add(id);
}

Future<void> qaShot(WidgetTester tester, String name) =>
    _capture(tester, '${qaArtifactsDir()}/app/$name.png');

Future<void> _capture(WidgetTester tester, String path) async {
  await tester.pump();
  final view = tester.binding.renderViews.first;
  final layer = view.debugLayer;
  if (layer is! OffsetLayer) return;
  final bounds = Offset.zero & view.size;
  await tester.runAsync(() async {
    final ui.Image image = await layer.toImage(bounds);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data.buffer.asUint8List());
  });
}
