@TestOn('linux || mac-os')
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'support/jpeg_inspect.dart';

const _sof0 = 0xC0;
const _sof1 = 0xC1;
const _sof2 = 0xC2;
const _app0 = 0xE0;

double _psnr(Uint8List rgba, img.Image decoded) {
  var sum = 0.0;
  for (var y = 0; y < decoded.height; y++) {
    for (var x = 0; x < decoded.width; x++) {
      final p = decoded.getPixel(x, y);
      final i = (y * decoded.width + x) * 4;
      for (final (c, v) in [(0, p.r), (1, p.g), (2, p.b)]) {
        final d = rgba[i + c] - v.toDouble();
        sum += d * d;
      }
    }
  }
  final mse = sum / (decoded.width * decoded.height * 3);
  return 10 * math.log(255 * 255 / mse) / math.ln10;
}

void main() {
  const spec = MediaSpec();

  test('le moteur natif est jpegli', () {
    expect(jpegEncoderIsJpegli, isTrue);
  });

  test('photo 2048 px : JPEG progressif conforme au contrat', () async {
    const w = 2048, h = 1536;
    final rgba = syntheticPhoto(w, h);
    final bytes = await encodeJpeg(rgba, w, h);

    expect(bytes.sublist(0, 2), [0xFF, 0xD8]);
    expect(bytes.sublist(bytes.length - 2), [0xFF, 0xD9]);
    final segments = jpegHeaderSegments(bytes);
    final appMarkers = segments
        .where((s) => s.marker >= 0xE0 && s.marker <= 0xEF)
        .map((s) => s.marker)
        .toList();
    expect(appMarkers, [_app0]);
    expect(
      String.fromCharCodes(segments.first.payload.sublist(0, 5)),
      'JFIF\u0000',
    );
    expect(segments.where((s) => s.marker == 0xFE), isEmpty);

    final frame = jpegFrame(bytes);
    expect(frame.marker, _sof2);
    expect(frame.precision, 8);
    expect((frame.width, frame.height), (w, h));
    expect(frame.sampling, [0x11, 0x11, 0x11]);

    final decoded = img.decodeJpg(bytes)!;
    expect((decoded.width, decoded.height), (w, h));
    expect(decoded.exif.isEmpty, isTrue);
    expect(_psnr(rgba, decoded), greaterThan(30));
    expect(bytes.length, lessThanOrEqualTo(spec.photoMaxBytes));
  });

  test('séquentiel : SOF0 ou SOF1 et décodable', () async {
    const w = 640, h = 480;
    final bytes = await encodeJpeg(
      syntheticPhoto(w, h),
      w,
      h,
      progressive: false,
    );
    expect([_sof0, _sof1], contains(jpegFrame(bytes).marker));
    expect(img.decodeJpg(bytes)!.width, w);
  });

  test('vignette 400 px qualité 80 sous le plafond', () async {
    final size = fitLongSide(2048, 1536, spec.thumbMaxLongSide);
    final bytes = await encodeJpeg(
      syntheticPhoto(size.width, size.height),
      size.width,
      size.height,
      quality: MediaSpec.thumbQuality,
    );
    final frame = jpegFrame(bytes);
    expect((frame.width, frame.height), (400, 300));
    expect(bytes.length, lessThanOrEqualTo(spec.thumbMaxBytes));
  });

  test('ordre des canaux RVBA respecté', () async {
    const w = 64, h = 64;
    final rgba = Uint8List(w * h * 4);
    for (var i = 0; i < rgba.length; i += 4) {
      rgba
        ..[i] = 220
        ..[i + 1] = 30
        ..[i + 2] = 40
        ..[i + 3] = 255;
    }
    final p = img.decodeJpg(await encodeJpeg(rgba, w, h))!.getPixel(32, 32);
    expect(p.r, closeTo(220, 6));
    expect(p.g, closeTo(30, 6));
    expect(p.b, closeTo(40, 6));
  });

  test('qualité plus basse, fichier plus petit', () async {
    const w = 800, h = 600;
    final rgba = syntheticPhoto(w, h, seed: 3);
    final q85 = await encodeJpeg(rgba, w, h);
    final q60 = await encodeJpeg(rgba, w, h, quality: 60);
    expect(q60.length, lessThan(q85.length));
  });

  test('encodeJpegWithin descend la qualité jusqu\'au plafond', () async {
    const w = 800, h = 600;
    final rgba = syntheticPhoto(w, h, seed: 4);
    final full = await encodeJpeg(rgba, w, h);
    final capped = await encodeJpegWithin(
      rgba,
      w,
      h,
      maxBytes: full.length - 1,
    );
    expect(capped.length, lessThan(full.length));
    await expectLater(
      encodeJpegWithin(rgba, w, h, maxBytes: 100),
      throwsA(
        isA<JpegEncodeException>().having(
          (e) => e.code,
          'code',
          JpegEncodeError.tooLarge,
        ),
      ),
    );
  });

  test('entrées invalides refusées', () async {
    await expectLater(
      encodeJpeg(Uint8List(10), 2, 2),
      throwsA(isA<JpegEncodeException>()),
    );
    await expectLater(
      encodeJpeg(Uint8List(16), 2, 2, quality: 0),
      throwsA(isA<JpegEncodeException>()),
    );
  });

  test('échelle de qualité', () {
    expect(qualityLadder(85, 50), [85, 80, 75, 70, 65, 60, 55, 50]);
    expect(qualityLadder(80, 78), [80, 78]);
    expect(qualityLadder(50, 50), [50]);
  });
}
