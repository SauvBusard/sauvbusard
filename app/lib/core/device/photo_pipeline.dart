import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

const maxPhotoSide = 2048;
const photoJpegQuality = 85;

class ProcessedPhoto {
  const ProcessedPhoto({
    required this.bytes,
    required this.width,
    required this.height,
  });

  final Uint8List bytes;
  final int width;
  final int height;
}

img.Image _decode(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Unsupported image');
  }
  return img.bakeOrientation(decoded);
}

ProcessedPhoto _encode(img.Image image) {
  var out = image;
  final longSide = math.max(out.width, out.height);
  if (longSide > maxPhotoSide) {
    out = out.width >= out.height
        ? img.copyResize(out, width: maxPhotoSide)
        : img.copyResize(out, height: maxPhotoSide);
  }
  out.exif = img.ExifData();
  final bytes = Uint8List.fromList(img.encodeJpg(out, quality: photoJpegQuality));
  return ProcessedPhoto(bytes: bytes, width: out.width, height: out.height);
}

ProcessedPhoto compressForUploadSync(Uint8List bytes) => _encode(_decode(bytes));

ProcessedPhoto rotateQuarterTurnsSync(({Uint8List bytes, int turns}) args) {
  final image = _decode(args.bytes);
  final angle = (args.turns % 4) * 90;
  return _encode(angle == 0 ? image : img.copyRotate(image, angle: angle));
}

ProcessedPhoto adjustBrightnessSync(({Uint8List bytes, double percent}) args) {
  final image = _decode(args.bytes);
  final adjusted = args.percent == 0
      ? image
      : img.adjustColor(image, brightness: 1 + args.percent / 100);
  return _encode(adjusted);
}

Future<ProcessedPhoto> compressForUpload(Uint8List bytes) =>
    compute(compressForUploadSync, bytes);

Future<ProcessedPhoto> rotateQuarterTurns(Uint8List bytes, int turns) =>
    compute(rotateQuarterTurnsSync, (bytes: bytes, turns: turns));

Future<ProcessedPhoto> adjustBrightness(Uint8List bytes, double percent) =>
    compute(adjustBrightnessSync, (bytes: bytes, percent: percent));
