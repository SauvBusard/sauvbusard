import 'package:busard_media/busard_media.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const spec = MediaSpec();

  group('fitVideoBox', () {
    test('4K paysage ramené en 1080p', () {
      expect(fitVideoBox(3840, 2160), const Size2(1920, 1080));
    });
    test('4K portrait : cadre 1080 x 1920', () {
      expect(fitVideoBox(2160, 3840), const Size2(1080, 1920));
    });
    test('4:3 limité par le côté court', () {
      expect(fitVideoBox(4032, 3024), const Size2(1440, 1080));
    });
    test('21:9 limité par le côté long', () {
      expect(fitVideoBox(2560, 1080), const Size2(1920, 810));
    });
    test('jamais agrandie, dimensions paires', () {
      expect(fitVideoBox(1280, 720), const Size2(1280, 720));
      expect(fitVideoBox(641, 359), const Size2(640, 358));
    });
  });

  group('fitLongSide', () {
    test('affiche 1280 et vignette 400 gardent le rapport', () {
      for (final (w, h) in [
        (1920, 1080),
        (1080, 1920),
        (1440, 1080),
        (1920, 810),
      ]) {
        for (final max in [spec.posterMaxLongSide, spec.thumbMaxLongSide]) {
          final s = fitLongSide(w, h, max);
          expect(s.longSide, max);
          expect(
            (s.width * h - s.height * w).abs(),
            lessThanOrEqualTo(w > h ? w : h),
          );
        }
      }
    });
    test('pas d\'agrandissement', () {
      expect(fitLongSide(300, 200, 400), const Size2(300, 200));
    });
    test('dimensions invalides', () {
      expect(() => fitLongSide(0, 10, 400), throwsArgumentError);
    });
  });

  group('TrimWindow', () {
    test('vidéo courte : pas de découpe', () {
      final w = TrimWindow.at(sourceDurationMs: 12000, startMs: 5000);
      expect(w, isA<TrimWindow>().having((w) => w.startMs, 'start', 0));
      expect(w.durationMs, 12000);
      expect(w.needsTrim(12000), isFalse);
    });
    test('fenêtre fixe de 30 s et curseur borné', () {
      expect(
        TrimWindow.at(sourceDurationMs: 45000, startMs: 7000).endMs,
        37000,
      );
      expect(
        TrimWindow.at(sourceDurationMs: 45000, startMs: 20000).startMs,
        15000,
      );
      expect(TrimWindow.at(sourceDurationMs: 45000, startMs: -10).startMs, 0);
      expect(
        TrimWindow.at(sourceDurationMs: 45000, startMs: 0).needsTrim(45000),
        isTrue,
      );
    });
    test('durée source nulle refusée', () {
      expect(
        () => TrimWindow.at(sourceDurationMs: 0, startMs: 0),
        throwsArgumentError,
      );
    });
  });

  test('cadence plafonnée à 30 sans dépasser la source', () {
    expect(targetFrameRate(59.94, 30), 30);
    expect(targetFrameRate(120, 30), 30);
    expect(targetFrameRate(24, 30), 24);
    expect(targetFrameRate(29.97, 30), 30);
    expect(targetFrameRate(0, 30), 30);
  });

  test('instant de l\'affiche', () {
    expect(posterTimeMs(15000), 1000);
    expect(posterTimeMs(1500), 750);
  });

  group('checkSource', () {
    VideoProbe probe(int ms) =>
        VideoProbe(durationMs: ms, width: 1920, height: 1080);

    test('trop courte', () {
      final w = TrimWindow.at(sourceDurationMs: 800, startMs: 0);
      expect(
        () => checkSource(probe(800), w, spec),
        throwsA(
          isA<VideoException>().having(
            (e) => e.code,
            'code',
            VideoErrorCode.tooShort,
          ),
        ),
      );
    });
    test('fenêtre plus longue que 30 s', () {
      final w = TrimWindow.at(
        sourceDurationMs: 45000,
        startMs: 0,
        maxDurationMs: 40000,
      );
      expect(
        () => checkSource(probe(45000), w, spec),
        throwsA(
          isA<VideoException>().having(
            (e) => e.code,
            'code',
            VideoErrorCode.tooLong,
          ),
        ),
      );
    });
    test('entrée sans dimensions', () {
      final w = TrimWindow.at(sourceDurationMs: 5000, startMs: 0);
      expect(
        () => checkSource(
          const VideoProbe(durationMs: 5000, width: 0, height: 0),
          w,
          spec,
        ),
        throwsA(
          isA<VideoException>().having(
            (e) => e.code,
            'code',
            VideoErrorCode.unsupportedInput,
          ),
        ),
      );
    });
  });

  test('paramètres de transcodage', () {
    const probe = VideoProbe(
      durationMs: 45000,
      width: 2160,
      height: 3840,
      rotation: 90,
      frameRate: 60,
    );
    final params = transcodeParams(
      source: 's.mp4',
      output: 'o.mp4',
      probe: probe,
      window: TrimWindow.at(sourceDurationMs: 45000, startMs: 10000),
    );
    expect(params.toMap(), {
      'source': 's.mp4',
      'output': 'o.mp4',
      'startMs': 10000,
      'durationMs': 30000,
      'width': 1080,
      'height': 1920,
      'frameRate': 30,
      'bitrateBps': 3000000,
      'keyFrameIntervalS': 2,
    });
    expect(params.withBitrate(2000000).bitrateBps, 2000000);
  });

  group('checkTranscoded', () {
    TranscodedVideo video({
      int bytes = 11250000,
      int ms = 30000,
      int w = 1920,
      int h = 1080,
    }) => TranscodedVideo(
      path: 'o.mp4',
      bytes: bytes,
      durationMs: ms,
      width: w,
      height: h,
    );

    test('vidéo conforme', () {
      expect(checkTranscoded(video(), spec), isEmpty);
    });
    test('débit et taille', () {
      expect(checkTranscoded(video(bytes: 15000001), spec), {
        VideoViolation.bitrate,
      });
      expect(checkTranscoded(video(bytes: 17000000), spec), {
        VideoViolation.bitrate,
        VideoViolation.tooLarge,
      });
    });
    test('durées et définition', () {
      expect(checkTranscoded(video(ms: 30500, bytes: 1000), spec), isEmpty);
      expect(checkTranscoded(video(ms: 30501, bytes: 1000), spec), {
        VideoViolation.tooLong,
      });
      expect(checkTranscoded(video(ms: 999, bytes: 1000), spec), {
        VideoViolation.tooShort,
      });
      expect(checkTranscoded(video(w: 1080, h: 1920), spec), isEmpty);
      expect(checkTranscoded(video(w: 2160, h: 1080), spec), {
        VideoViolation.dimensions,
      });
    });
  });
}
