import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

const _thumbSide = 400;
const _thumbQuality = 80;

Uint8List? _thumbSync(Uint8List data) {
  final decoded = img.decodeJpg(data);
  if (decoded == null) return null;
  final resized = math.max(decoded.width, decoded.height) <= _thumbSide
      ? decoded
      : decoded.width >= decoded.height
      ? img.copyResize(decoded, width: _thumbSide)
      : img.copyResize(decoded, height: _thumbSide);
  resized.exif = img.ExifData();
  return Uint8List.fromList(img.encodeJpg(resized, quality: _thumbQuality));
}

Future<Uint8List?> thumbnailFor(Uint8List data) => compute(_thumbSync, data);
