import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sauvbusard/core/device/photo_assistant.dart';
import 'package:sauvbusard/core/device/photo_pipeline.dart';

Uint8List _jpegWithGps({int width = 3000, int height = 1500}) {
  final image = img.Image(width: width, height: height);
  for (final p in image) {
    p
      ..r = (p.x * 255 ~/ width)
      ..g = (p.y * 255 ~/ height)
      ..b = 128;
  }
  image.exif.gpsIfd.gpsLatitude = 48.68;
  image.exif.gpsIfd.gpsLongitude = 5.89;
  return Uint8List.fromList(img.encodeJpg(image, quality: 92));
}

bool _containsExif(Uint8List bytes) =>
    latin1.decode(bytes, allowInvalid: true).contains('Exif');

void main() {
  test('compression resizes to 2048 px and strips EXIF', () {
    final source = _jpegWithGps();
    expect(_containsExif(source), isTrue);

    final result = compressForUploadSync(source);

    expect(math.max(result.width, result.height), 2048);
    expect(result.width, 2048);
    expect(_containsExif(result.bytes), isFalse);
    final decoded = img.decodeJpg(result.bytes)!;
    expect(decoded.exif.isEmpty, isTrue);
    expect(decoded.width, 2048);
  });

  test('small images are kept at their size', () {
    final result = compressForUploadSync(_jpegWithGps(width: 800, height: 600));
    expect(result.width, 800);
    expect(result.height, 600);
  });

  test('rotation swaps the dimensions', () {
    final result = rotateQuarterTurnsSync(
      (bytes: _jpegWithGps(width: 800, height: 600), turns: 1),
    );
    expect(result.width, 600);
    expect(result.height, 800);
  });

  test('brightness changes the pixel values', () {
    final source = _jpegWithGps(width: 200, height: 100);
    final lighter = adjustBrightnessSync((bytes: source, percent: 20));
    final before = img.decodeJpg(source)!.getPixel(100, 50);
    final after = img.decodeJpg(lighter.bytes)!.getPixel(100, 50);
    expect(after.b, greaterThan(before.b));
  });

  test('blur score is low for a flat image and high for a sharp one', () {
    final flat = img.Image(width: 300, height: 300);
    for (final p in flat) {
      p
        ..r = 120
        ..g = 120
        ..b = 120;
    }
    final sharp = img.Image(width: 300, height: 300);
    for (final p in sharp) {
      final v = ((p.x ~/ 2) + (p.y ~/ 2)) % 2 == 0 ? 0 : 255;
      p
        ..r = v
        ..g = v
        ..b = v;
    }
    final flatScore = laplacianVariance(Uint8List.fromList(img.encodePng(flat)));
    final sharpScore = laplacianVariance(Uint8List.fromList(img.encodePng(sharp)));
    expect(flatScore, lessThan(60));
    expect(sharpScore, greaterThan(60));
  });
}
