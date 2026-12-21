import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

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

Duration qaWait() =>
    qaFailures.isEmpty ? const Duration(seconds: 10) : const Duration(seconds: 3);

void qaFinish() {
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
]) async {
  final started = DateTime.now();
  Object? error;
  try {
    if (action != null) await action();
  } catch (e) {
    error = e;
  }
  final relative = 'app/$id.png';
  try {
    await _capture(tester, '${qaArtifactsDir()}/$relative');
  } catch (_) {}
  final line = jsonEncode({
    'id': id,
    'target': 'app',
    'title': title,
    'status': error == null ? 'pass' : 'fail',
    'duration_ms': DateTime.now().difference(started).inMilliseconds,
    'screenshot': relative,
    'error': error?.toString(),
  });
  final dir = Directory('${qaArtifactsDir()}/app')..createSync(recursive: true);
  File('${dir.path}/steps.jsonl')
      .writeAsStringSync('$line\n', mode: FileMode.append);
  if (error != null) qaFailures.add(id);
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
