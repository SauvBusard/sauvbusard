import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum ImageNormalizeError {
  empty,
  unsupportedFormat,
  tooLarge,
  unreadable,
  unavailable,
}

class ImageNormalizeException implements Exception {
  const ImageNormalizeException(this.code, [this.detail]);

  final ImageNormalizeError code;
  final String? detail;

  @override
  String toString() =>
      'ImageNormalizeException(${code.name}${detail == null ? '' : ', $detail'})';
}

class NormalizedImage {
  const NormalizedImage({
    required this.bytes,
    required this.width,
    required this.height,
    required this.sourceWidth,
    required this.sourceHeight,
    required this.decoder,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final int sourceWidth;
  final int sourceHeight;
  final String decoder;
}

abstract interface class ImageNormalizer {
  Future<NormalizedImage> normalize(
    String path, {
    required int maxLongSide,
    int quality = 95,
  });
}

class MethodChannelImageNormalizer implements ImageNormalizer {
  const MethodChannelImageNormalizer();

  static const _methods = MethodChannel('org.sauvbusard.busard_media/video');

  static bool get _nativeTarget =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<NormalizedImage> normalize(
    String path, {
    required int maxLongSide,
    int quality = 95,
  }) async {
    if (!_nativeTarget) {
      throw const ImageNormalizeException(ImageNormalizeError.unavailable);
    }
    try {
      final map = await _methods.invokeMapMethod<String, Object?>(
        'normalizeImage',
        {'path': path, 'maxLongSide': maxLongSide, 'quality': quality},
      );
      if (map == null) {
        throw const ImageNormalizeException(
          ImageNormalizeError.unreadable,
          'null',
        );
      }
      return NormalizedImage(
        bytes: map['bytes']! as Uint8List,
        width: map['width']! as int,
        height: map['height']! as int,
        sourceWidth: (map['sourceWidth'] as int?) ?? 0,
        sourceHeight: (map['sourceHeight'] as int?) ?? 0,
        decoder: '${map['decoder']}',
      );
    } on PlatformException catch (e) {
      throw ImageNormalizeException(
        ImageNormalizeError.values.asNameMap()[e.code] ??
            ImageNormalizeError.unreadable,
        e.message,
      );
    } on MissingPluginException {
      throw const ImageNormalizeException(ImageNormalizeError.unavailable);
    }
  }
}
