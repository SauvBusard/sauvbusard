import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/image_intake.dart';
import '../../../core/device/photo_failure.dart';
import '../../../core/device/providers.dart';
import '../../../i18n/strings.g.dart';

String imageIntakeText(
  ImageIntakeException error, {
  PhotoOrigin? origin,
  String? cameraLabel,
  String? galleryLabel,
}) {
  final m = t.imageIntake;
  final camera = cameraLabel ?? m.other_camera;
  final gallery = galleryLabel ?? m.other_gallery;
  final other = switch (error.reason) {
    ImageIntakeReason.cameraDenied || ImageIntakeReason.noCamera => gallery,
    _ => (error.origin ?? origin) == PhotoOrigin.gallery ? camera : gallery,
  };
  return switch (error.reason) {
    ImageIntakeReason.unreadable => m.unreadable(other: other),
    ImageIntakeReason.unsupportedFormat => m.unsupported_format(other: other),
    ImageIntakeReason.empty => m.empty(other: other),
    ImageIntakeReason.notAnImage => m.not_image(other: other),
    ImageIntakeReason.tooLarge => m.too_large(other: other),
    ImageIntakeReason.notDownloaded => m.not_downloaded(other: other),
    ImageIntakeReason.cameraDenied => m.camera_denied(other: other),
    ImageIntakeReason.noCamera => m.no_camera(other: other),
    ImageIntakeReason.pickerFailed => m.picker_failed(other: other),
  };
}

bool isIntakeError(Object error) =>
    error is ImageIntakeException ||
    error is PlatformException ||
    error is FileSystemException;

PhotoFailure recordImageFailure(
  WidgetRef ref,
  Object error, {
  PhotoOrigin? origin,
  PhotoStage stage = PhotoStage.decode,
  StackTrace? stack,
}) {
  final failure = classifyPhotoFailure(error, stage, origin: origin);
  unawaited(
    ref.read(imageDiagnosticsProvider).record(photoFailureJournal(error, failure, stack)),
  );
  return failure;
}

String photoErrorCode(
  Object error,
  PhotoOrigin? origin, {
  PhotoStage stage = PhotoStage.decode,
}) => classifyPhotoFailure(error, stage, origin: origin).encoded;

String stageText(PhotoStage stage, {String? other}) {
  final m = t.imageIntake;
  final alt = other ?? m.other_gallery;
  return switch (stage) {
    PhotoStage.pick => m.stage_pick(other: alt),
    PhotoStage.read => m.stage_read(other: alt),
    PhotoStage.decode => m.stage_decode(other: alt),
    PhotoStage.edit => m.stage_edit(other: alt),
    PhotoStage.encode => m.stage_encode(other: alt),
    PhotoStage.save => m.stage_save,
  };
}

String photoFailureText(
  PhotoFailure failure, {
  String? cameraLabel,
  String? galleryLabel,
}) {
  final other = (failure.origin ?? PhotoOrigin.gallery) == PhotoOrigin.gallery
      ? (cameraLabel ?? t.imageIntake.other_camera)
      : (galleryLabel ?? t.imageIntake.other_gallery);
  final reason = failure.reason;
  final base = reason != null
      ? imageIntakeText(
          ImageIntakeException(reason, origin: failure.origin),
          cameraLabel: cameraLabel,
          galleryLabel: galleryLabel,
        )
      : stageText(failure.stage, other: other);
  return '$base\n${t.imageIntake.code(code: failure.code)}';
}

String? photoErrorText(String code, {String? cameraLabel, String? galleryLabel}) {
  final failure = PhotoFailure.parse(code);
  if (failure == null) return null;
  return photoFailureText(failure, cameraLabel: cameraLabel, galleryLabel: galleryLabel);
}
