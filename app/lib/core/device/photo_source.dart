
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

enum PhotoOrigin { camera, gallery }

class PickedPhoto {
  const PickedPhoto({required this.bytes, required this.name});

  final Uint8List bytes;
  final String name;
}

abstract class PhotoSource {
  Future<PickedPhoto?> pick(PhotoOrigin origin);
}

class ImagePickerPhotoSource implements PhotoSource {
  ImagePickerPhotoSource([ImagePicker? picker])
      : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedPhoto?> pick(PhotoOrigin origin) async {
    final file = await _picker.pickImage(
      source: origin == PhotoOrigin.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 4096,
      maxHeight: 4096,
    );
    if (file == null) return null;
    return PickedPhoto(bytes: await file.readAsBytes(), name: file.name);
  }
}

class FakePhotoSource implements PhotoSource {
  FakePhotoSource({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  PhotoOrigin? lastOrigin;
  int pickCount = 0;
  bool cancelNext = false;

  @override
  Future<PickedPhoto?> pick(PhotoOrigin origin) async {
    lastOrigin = origin;
    pickCount++;
    if (cancelNext) {
      cancelNext = false;
      return null;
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
