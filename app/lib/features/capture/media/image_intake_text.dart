import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/device/image_intake.dart';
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

void recordImageFailure(WidgetRef ref, Object error, {PhotoOrigin? origin}) {
  final entry = error is ImageIntakeException || isIntakeError(error)
      ? intakeFromAny(error, origin: origin).summary
      : '${origin?.name ?? '-'} autre ${scrubDiagnostic('${error.runtimeType}: $error')}';
  unawaited(ref.read(imageDiagnosticsProvider).record(entry));
}

String photoErrorCode(Object error, PhotoOrigin? origin) {
  if (!isIntakeError(error)) return 'failed';
  final intake = intakeFromAny(error, origin: origin);
  return 'intake:${intake.reason.name}:${(intake.origin ?? origin)?.name ?? ''}';
}

String? photoIntakeText(String code, {String? cameraLabel, String? galleryLabel}) {
  final parts = code.split(':');
  if (parts.length != 3 || parts[0] != 'intake') return null;
  final reason = ImageIntakeReason.values.asNameMap()[parts[1]];
  if (reason == null) return null;
  return imageIntakeText(
    ImageIntakeException(reason, origin: PhotoOrigin.values.asNameMap()[parts[2]]),
    cameraLabel: cameraLabel,
    galleryLabel: galleryLabel,
  );
}
