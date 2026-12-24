
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'image_intake.dart';

export 'image_intake.dart' show ImageIntakeException, ImageIntakeReason, PhotoOrigin, PickedPhoto;

abstract class PhotoSource {
  Future<PickedPhoto?> pick(PhotoOrigin origin);
}

abstract interface class LostPhotoRecovery {
  Future<PickedPhoto?> recoverLost();
}

Future<PickedPhoto?> pickAndNormalize({
  required Future<XFile?> Function(PhotoOrigin origin) pickFile,
  required PhotoIntake intake,
  required PhotoOrigin origin,
  Future<void> Function(String path)? discard,
}) async {
  final XFile? file;
  try {
    file = await pickFile(origin);
  } on Object catch (e) {
    throw intakeFromPickerError(e, origin);
  }
  if (file == null) return null;
  try {
    return await intake.process(path: file.path, name: file.name, origin: origin);
  } finally {
    await discard?.call(file.path);
  }
}

Future<PickedPhoto?> recoverLostPhoto({
  required ImagePicker picker,
  required PhotoIntake intake,
  Future<void> Function(String path)? discard,
}) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return null;
  final LostDataResponse lost;
  try {
    lost = await picker.retrieveLostData();
  } on Object {
    return null;
  }
  if (lost.isEmpty) return null;
  final error = lost.exception;
  if (error != null) throw intakeFromPickerError(error, PhotoOrigin.camera);
  final file = lost.file ?? lost.files?.firstOrNull;
  if (file == null || lost.type == RetrieveType.video) return null;
  try {
    return await intake.process(
      path: file.path,
      name: file.name,
      origin: PhotoOrigin.camera,
    );
  } finally {
    await discard?.call(file.path);
  }
}

class ImagePickerPhotoSource implements PhotoSource, LostPhotoRecovery {
  ImagePickerPhotoSource({ImagePicker? picker, PhotoIntake? intake})
    : _picker = picker ?? ImagePicker(),
      _intake = intake ?? PhotoIntake();

  final ImagePicker _picker;
  final PhotoIntake _intake;

  @override
  Future<PickedPhoto?> pick(PhotoOrigin origin) => pickAndNormalize(
    pickFile: (origin) => _picker.pickImage(
      source: origin == PhotoOrigin.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      requestFullMetadata: false,
    ),
    intake: _intake,
    origin: origin,
  );

  @override
  Future<PickedPhoto?> recoverLost() =>
      recoverLostPhoto(picker: _picker, intake: _intake);
}

class FakePhotoSource implements PhotoSource {
  FakePhotoSource({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  PhotoOrigin? lastOrigin;
  int pickCount = 0;
  bool cancelNext = false;
  ImageIntakeException? failNext;
  Object? failNextWith;
  PickedPhoto? nextPhoto;

  @override
  Future<PickedPhoto?> pick(PhotoOrigin origin) async {
    lastOrigin = origin;
    pickCount++;
    if (cancelNext) {
      cancelNext = false;
      return null;
    }
    final unexpected = failNextWith;
    if (unexpected != null) {
      failNextWith = null;
      throw unexpected;
    }
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      throw failure.withOrigin(origin);
    }
    final next = nextPhoto;
    if (next != null) {
      nextPhoto = null;
      return next;
    }
    final name = origin == PhotoOrigin.camera ? 'harrier_1.jpg' : 'harrier_2.jpg';
    try {
      final data = await _bundle.load('assets/qa/$name');
      return PickedPhoto(bytes: data.buffer.asUint8List(), name: name);
    } catch (_) {
      return PickedPhoto(bytes: _generated(origin), name: name);
    }
  }

  Uint8List _generated(PhotoOrigin origin) {
    final image = img.Image(width: 640, height: 480);
    final base = origin == PhotoOrigin.camera ? 90 : 160;
    for (final pixel in image) {
      final stripe = ((pixel.x ~/ 16) + (pixel.y ~/ 16)) % 2 == 0 ? 40 : 0;
      pixel
        ..r = base + stripe
        ..g = 120 + stripe
        ..b = 200 - stripe;
    }
    return img.encodeJpg(image, quality: 90);
  }
}
