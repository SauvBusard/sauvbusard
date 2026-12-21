import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _definedDir = String.fromEnvironment('QA_ARTIFACTS_DIR');

String qaArtifactsDir() {
  if (_definedDir.isNotEmpty) return _definedDir;
  final env = Platform.environment['QA_ARTIFACTS_DIR'];
  if (env != null && env.isNotEmpty) return env;
  return '${Directory.current.path}/../qa/artifacts/local';
}

Future<void> qaStep(
  WidgetTester tester,
  String id,
  String title, [
  FutureOr<void> Function()? action,
]) async {
  final started = DateTime.now();
  Object? error;
  StackTrace? trace;
  try {
    if (action != null) await action();
  } catch (e, s) {
    error = e;
    trace = s;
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
  if (error != null) {
    Error.throwWithStackTrace(error, trace ?? StackTrace.current);
  }
}

Future<void> _capture(WidgetTester tester, String path) async {
  await tester.pump();
  RenderRepaintBoundary? best;
  var bestArea = 0.0;
  for (final element in find.byType(RepaintBoundary).evaluate()) {
    final render = element.renderObject;
    if (render is RenderRepaintBoundary && render.hasSize) {
      final area = render.size.width * render.size.height;
      if (area > bestArea) {
        best = render;
        bestArea = area;
      }
    }
  }
  if (best == null) return;
  final boundary = best;
  await tester.runAsync(() async {
    final ui.Image image = await boundary.toImage(pixelRatio: 1.0);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return;
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(data.buffer.asUint8List());
  });
}
