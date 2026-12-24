import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('org.sauvbusard.busard_media/video');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  void reply(Future<Object?> Function(MethodCall call) handler) {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, handler);
  }

  test('sends the path and limits, returns the normalised image', () async {
    MethodCall? seen;
    reply((call) async {
      seen = call;
      return {
        'bytes': Uint8List.fromList([0xFF, 0xD8]),
        'width': 2048,
        'height': 1536,
        'sourceWidth': 8000,
        'sourceHeight': 6000,
        'decoder': 'imagedecoder',
      };
    });
    final image = await const MethodChannelImageNormalizer().normalize(
      '/cache/a.heic',
      maxLongSide: 2048,
    );
    expect(seen!.method, 'normalizeImage');
    expect(seen!.arguments, {
      'path': '/cache/a.heic',
      'maxLongSide': 2048,
      'quality': 95,
    });
    expect((image.width, image.height, image.sourceWidth), (2048, 1536, 8000));
    expect(image.decoder, 'imagedecoder');
  });

  test('maps native error codes and unknown codes', () async {
    for (final (code, expected) in [
      ('empty', ImageNormalizeError.empty),
      ('unsupportedFormat', ImageNormalizeError.unsupportedFormat),
      ('tooLarge', ImageNormalizeError.tooLarge),
      ('unreadable', ImageNormalizeError.unreadable),
      ('encoderFailed', ImageNormalizeError.unreadable),
      ('unsupportedInput', ImageNormalizeError.unreadable),
    ]) {
      reply((call) async => throw PlatformException(code: code, message: 'detail'));
      await expectLater(
        const MethodChannelImageNormalizer().normalize('/x', maxLongSide: 2048),
        throwsA(
          isA<ImageNormalizeException>()
              .having((e) => e.code, 'code', expected)
              .having((e) => e.detail, 'detail', 'detail'),
        ),
        reason: code,
      );
    }
  });

  test('is unavailable off Android and iOS and without the plugin', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await expectLater(
      const MethodChannelImageNormalizer().normalize('/x', maxLongSide: 2048),
      throwsA(isA<ImageNormalizeException>().having((e) => e.code, 'code', ImageNormalizeError.unavailable)),
    );
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    await expectLater(
      const MethodChannelImageNormalizer().normalize('/x', maxLongSide: 2048),
      throwsA(isA<ImageNormalizeException>().having((e) => e.code, 'code', ImageNormalizeError.unavailable)),
    );
  });
}
