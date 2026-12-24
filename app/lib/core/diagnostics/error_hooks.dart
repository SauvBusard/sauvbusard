import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import 'diagnostic_journal.dart';
import 'scrub.dart';

String describeUncaught(Object error, StackTrace? stack) {
  final where = stackExcerpt(stack);
  return '${errorTypeName(error)}: ${scrubDiagnostic('$error')}${where.isEmpty ? '' : ' @ $where'}';
}

DiagnosticJournal? _active;
FlutterExceptionHandler? _flutterHook;
ui.ErrorCallback? _platformHook;

void installErrorHooks(DiagnosticJournal journal) {
  _active = journal;
  if (FlutterError.onError != _flutterHook) {
    final previous = FlutterError.onError;
    _flutterHook = (details) {
      unawaited(
        _active?.record('flutter', describeUncaught(details.exception, details.stack)),
      );
      previous?.call(details);
    };
    FlutterError.onError = _flutterHook;
  }
  if (ui.PlatformDispatcher.instance.onError != _platformHook) {
    final previous = ui.PlatformDispatcher.instance.onError;
    _platformHook = (error, stack) {
      unawaited(_active?.record('platform', describeUncaught(error, stack)));
      return previous?.call(error, stack) ?? false;
    };
    ui.PlatformDispatcher.instance.onError = _platformHook;
  }
}
