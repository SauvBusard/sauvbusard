import 'dart:convert';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/device/photo_source.dart';

import 'harness.dart';
import 'qa_step.dart';

img.Image _scene() {
  final image = img.Image(width: 640, height: 480, numChannels: 4);
  for (final p in image) {
    final stripe = ((p.x ~/ 16) + (p.y ~/ 16)) % 2 == 0 ? 40 : 0;
    p
      ..r = 90 + stripe
      ..g = 140 + stripe
      ..b = 200 - stripe
      ..a = 255;
  }
  return image;
}

PickedPhoto transparentScreenshot() {
  final image = _scene();
  for (final p in image) {
    if (p.x < 320) {
      p
        ..r = 0
        ..g = 0
        ..b = 0
        ..a = 0;
    }
  }
  return PickedPhoto(bytes: Uint8List.fromList(img.encodePng(image)), name: 'capture.png');
}

PickedPhoto exifRotatedJpeg() {
  final image = _scene()..exif.imageIfd.orientation = 6;
  return PickedPhoto(bytes: Uint8List.fromList(img.encodeJpg(image, quality: 88)), name: 'IMG_0001.jpg');
}

PickedPhoto pdfDocument() => PickedPhoto(
  bytes: Uint8List.fromList(utf8.encode('%PDF-1.4\n1 0 obj<</Type/Catalog>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n')),
  name: 'carte.pdf',
);

PickedPhoto emptyFile() => PickedPhoto(bytes: Uint8List(0), name: 'vide.jpg');

Future<void> cardPickSettled(WidgetTester tester) async {
  final source = photoSource(tester);
  final deadline = DateTime.now().add(qaWait());
  while ((source.nextPhoto != null || source.failNext != null) && DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await waitGone(tester, find.text('Préparation de l\'image…'));
}
