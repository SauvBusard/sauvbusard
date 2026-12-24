import 'dart:io';

import 'package:flutter/services.dart';

import '../diagnostics/scrub.dart';
import 'image_intake.dart';

enum PhotoStage {
  pick('pick'),
  read('read'),
  decode('dec'),
  edit('edit'),
  encode('enc'),
  save('save');

  const PhotoStage(this.short);

  final String short;
}

class PhotoStageError implements Exception {
  const PhotoStageError(this.stage, this.cause, [this.causeStack]);

  final PhotoStage stage;
  final Object cause;
  final StackTrace? causeStack;

  @override
  String toString() => 'PhotoStageError(${stage.name}, ${cause.runtimeType})';
}

Future<T> photoStage<T>(PhotoStage stage, Future<T> Function() body) async {
  try {
    return await body();
  } on PhotoStageError {
    rethrow;
  } on Object catch (e, s) {
    throw PhotoStageError(stage, e, s);
  }
}

class PhotoFailure {
  const PhotoFailure({required this.stage, required this.type, this.reason, this.origin});

  final PhotoStage stage;
  final String type;
  final ImageIntakeReason? reason;
  final PhotoOrigin? origin;

  String get code => '${stage.short}-$type';

  String get encoded => 'fail:${stage.name}:$type:${reason?.name ?? ''}:${origin?.name ?? ''}';

  static PhotoFailure? parse(String value) {
    final parts = value.split(':');
    if (parts.length != 5 || parts[0] != 'fail') return null;
    final stage = PhotoStage.values.asNameMap()[parts[1]];
    if (stage == null || parts[2].isEmpty) return null;
    return PhotoFailure(
      stage: stage,
      type: parts[2],
      reason: ImageIntakeReason.values.asNameMap()[parts[3]],
      origin: PhotoOrigin.values.asNameMap()[parts[4]],
    );
  }

}

String _safeToken(String value) {
  final clean = value.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '');
  if (clean.isEmpty) return 'Error';
  return clean.length > 32 ? clean.substring(0, 32) : clean;
}

PhotoFailure classifyPhotoFailure(
  Object error,
  PhotoStage stage, {
  PhotoOrigin? origin,
}) {
  if (error is PhotoStageError) {
    return classifyPhotoFailure(error.cause, error.stage, origin: origin);
  }
  if (error is ImageIntakeException) {
    return PhotoFailure(
      stage: stage,
      type: error.reason.name,
      reason: error.reason,
      origin: error.origin ?? origin,
    );
  }
  if (error is PlatformException) {
    final intake = intakeFromAny(error, origin: origin);
    return PhotoFailure(
      stage: stage,
      type: _safeToken(error.code),
      reason: intake.reason,
      origin: intake.origin ?? origin,
    );
  }
  if (error is FileSystemException) {
    final intake = intakeFromAny(error, origin: origin);
    return PhotoFailure(
      stage: stage,
      type: 'fs${error.osError?.errorCode ?? 0}',
      reason: intake.reason,
      origin: intake.origin ?? origin,
    );
  }
  if (error is OutOfMemoryError) {
    return PhotoFailure(
      stage: stage,
      type: 'oom',
      reason: ImageIntakeReason.tooLarge,
      origin: origin,
    );
  }
  return PhotoFailure(stage: stage, type: errorTypeName(error), origin: origin);
}

String photoFailureJournal(Object error, PhotoFailure failure, StackTrace? stack) {
  if (error is PhotoStageError) {
    return photoFailureJournal(error.cause, failure, error.causeStack ?? stack);
  }
  if (error is ImageIntakeException) return '${failure.code} ${error.summary}';
  final where = stackExcerpt(stack);
  return '${failure.code} ${failure.origin?.name ?? '-'} ${scrubDiagnostic('${error.runtimeType}: $error')}'
      '${where.isEmpty ? '' : ' @ $where'}';
}
