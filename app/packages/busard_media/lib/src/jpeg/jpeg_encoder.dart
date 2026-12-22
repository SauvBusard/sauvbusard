import 'dart:typed_data';

import '../media_spec.dart';
import 'jpeg_encoder_native.dart'
    if (dart.library.js_interop) 'jpeg_encoder_web.dart'
    as platform;

class JpegEncodeException implements Exception {
  const JpegEncodeException(this.code, [this.detail]);

  final JpegEncodeError code;
  final String? detail;

  @override
  String toString() =>
      'JpegEncodeException(${code.name}${detail == null ? '' : ', $detail'})';
}

enum JpegEncodeError { invalidInput, encoderFailed, tooLarge }

bool get jpegEncoderIsJpegli => platform.isJpegli;

Future<Uint8List> encodeJpeg(
  Uint8List rgba,
  int width,
  int height, {
  int quality = MediaSpec.photoQuality,
  bool progressive = true,
}) async {
  if (width <= 0 ||
      height <= 0 ||
      width > 65535 ||
      height > 65535 ||
      rgba.length != width * height * 4) {
    throw const JpegEncodeException(JpegEncodeError.invalidInput, 'rgba');
  }
  if (quality < 1 || quality > 100) {
    throw const JpegEncodeException(JpegEncodeError.invalidInput, 'quality');
  }
  return platform.encode(rgba, width, height, quality, progressive);
}

Future<Uint8List> encodeJpegWithin(
  Uint8List rgba,
  int width,
  int height, {
  required int maxBytes,
  int quality = MediaSpec.photoQuality,
  int minQuality = MediaSpec.minQuality,
  bool progressive = true,
}) async {
  for (final q in qualityLadder(quality, minQuality)) {
    final bytes = await encodeJpeg(
      rgba,
      width,
      height,
      quality: q,
      progressive: progressive,
    );
    if (bytes.length <= maxBytes) {
      return bytes;
    }
  }
  throw JpegEncodeException(JpegEncodeError.tooLarge, '> $maxBytes octets');
}

List<int> qualityLadder(int quality, int minQuality, {int step = 5}) => [
  for (var q = quality; q > minQuality; q -= step) q,
  if (minQuality <= quality) minQuality,
];
