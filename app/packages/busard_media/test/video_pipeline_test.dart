@TestOn('linux || mac-os')
library;

import 'package:busard_media/busard_media.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/jpeg_inspect.dart';

class _FakePlatform implements VideoPlatform {
  _FakePlatform(this.results);

  final List<TranscodedVideo> results;
  final transcodes = <TranscodeParams>[];
  final frames = <(int, int, int)>[];

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<VideoProbe> probe(String source) async => const VideoProbe(
    durationMs: 45000,
    width: 3840,
    height: 2160,
    frameRate: 60,
    isHdr: true,
  );

  @override
  Future<TranscodedVideo> transcode(
    TranscodeParams params, {
    void Function(double progress)? onProgress,
  }) async {
    transcodes.add(params);
    onProgress?.call(1);
    return results.removeAt(0);
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<Uint8List> frameRgba(
    String path, {
    required int atMs,
    required int width,
    required int height,
  }) async {
    frames.add((atMs, width, height));
    return syntheticPhoto(width, height);
  }
}

TranscodedVideo _video({required int bytes, int w = 1920, int h = 1080}) =>
    TranscodedVideo(
      path: 'out.mp4',
      bytes: bytes,
      durationMs: 30000,
      width: w,
      height: h,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'chaîne complète : découpe, transcodage, affiche et vignette jpegli',
    () async {
      final platform = _FakePlatform([_video(bytes: 11000000)]);
      final progress = <double>[];
      final prepared = await VideoPipeline(platform: platform).prepare(
        source: 'in.mp4',
        outputPath: 'out.mp4',
        startMs: 12000,
        onProgress: progress.add,
      );
      final params = platform.transcodes.single;
      expect((params.startMs, params.durationMs), (12000, 30000));
      expect((params.width, params.height, params.frameRate), (1920, 1080, 30));
      expect(params.bitrateBps, 3000000);
      expect(progress, [1]);
      expect(platform.frames, [(1000, 1280, 720), (1000, 400, 225)]);
      expect((prepared.posterWidth, prepared.posterHeight), (1280, 720));
      expect(jpegFrame(prepared.poster).width, 1280);
      expect(
        prepared.poster.length,
        lessThanOrEqualTo(const MediaSpec().posterMaxBytes),
      );
      expect(jpegFrame(prepared.posterThumb).width, 400);
      expect(
        prepared.posterThumb.length,
        lessThanOrEqualTo(const MediaSpec().thumbMaxBytes),
      );
    },
  );

  test('débit dépassé : second passage à 2 Mbit/s', () async {
    final platform = _FakePlatform([
      _video(bytes: 16000000),
      _video(bytes: 7600000),
    ]);
    final prepared = await VideoPipeline(platform: platform)
        .prepare(source: 'in.mp4', outputPath: 'out.mp4');
    expect(platform.transcodes.map((p) => p.bitrateBps), [3000000, 2000000]);
    expect(prepared.video.bytes, 7600000);
  });

  test('toujours hors limites après le second passage : refus', () async {
    final platform = _FakePlatform([
      _video(bytes: 16000000),
      _video(bytes: 15500000),
    ]);
    await expectLater(
      VideoPipeline(platform: platform)
          .prepare(source: 'in.mp4', outputPath: 'out.mp4'),
      throwsA(
        isA<VideoException>().having(
          (e) => e.code,
          'code',
          VideoErrorCode.outputInvalid,
        ),
      ),
    );
  });

  test('définition hors cadre : refus sans second passage', () async {
    final platform = _FakePlatform([_video(bytes: 1000000, w: 2160, h: 1080)]);
    await expectLater(
      VideoPipeline(platform: platform)
          .prepare(source: 'in.mp4', outputPath: 'out.mp4'),
      throwsA(
        isA<VideoException>().having((e) => e.detail, 'detail', 'dimensions'),
      ),
    );
    expect(platform.transcodes, hasLength(1));
  });

  test('vidéo trop courte refusée avant le transcodage', () async {
    final platform = _FakePlatform([]);
    await expectLater(
      VideoPipeline(platform: platform).prepare(
        source: 'in.mp4',
        outputPath: 'out.mp4',
        probe: const VideoProbe(durationMs: 600, width: 1920, height: 1080),
      ),
      throwsA(
        isA<VideoException>().having(
          (e) => e.code,
          'code',
          VideoErrorCode.tooShort,
        ),
      ),
    );
    expect(platform.transcodes, isEmpty);
  });

  group('canal natif hors Android et iOS', () {
    const platform = MethodChannelVideoPlatform();

    test('non pris en charge', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(await platform.isSupported(), isFalse);
      await expectLater(
        platform.probe('in.mp4'),
        throwsA(
          isA<VideoException>().having(
            (e) => e.code,
            'code',
            VideoErrorCode.unsupportedPlatform,
          ),
        ),
      );
    });

    test('codes d\'erreur natifs convertis', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const channel = MethodChannel('org.sauvbusard.busard_media/video');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'hdrUnsupported', message: 'API 28');
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await expectLater(
        platform.probe('in.mp4'),
        throwsA(
          isA<VideoException>().having(
            (e) => e.code,
            'code',
            VideoErrorCode.hdrUnsupported,
          ),
        ),
      );
    });
  });
}
