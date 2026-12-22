import 'dart:typed_data';

import '../jpeg/jpeg_encoder.dart';
import '../media_spec.dart';
import 'video_math.dart';
import 'video_models.dart';
import 'video_platform.dart';

typedef JpegWithinEncoder = Future<Uint8List> Function(
  Uint8List rgba,
  int width,
  int height, {
  required int maxBytes,
  int quality,
});

Future<Uint8List> _defaultEncoder(
  Uint8List rgba,
  int width,
  int height, {
  required int maxBytes,
  int quality = MediaSpec.photoQuality,
}) =>
    encodeJpegWithin(rgba, width, height, maxBytes: maxBytes, quality: quality);

class VideoPipeline {
  VideoPipeline({
    this.platform = const MethodChannelVideoPlatform(),
    this.spec = const MediaSpec(),
    this.encoder = _defaultEncoder,
  });

  final VideoPlatform platform;
  final JpegWithinEncoder encoder;
  final MediaSpec spec;

  Future<bool> isSupported() => platform.isSupported();

  Future<VideoProbe> probe(String source) => platform.probe(source);

  Future<void> cancel() => platform.cancel();

  Future<PreparedVideo> prepare({
    required String source,
    required String outputPath,
    int startMs = 0,
    VideoProbe? probe,
    void Function(double progress)? onProgress,
  }) async {
    final info = probe ?? await platform.probe(source);
    final window = TrimWindow.at(
      sourceDurationMs: info.durationMs,
      startMs: startMs,
      maxDurationMs: spec.videoMaxDurationMs,
    );
    checkSource(info, window, spec);
    var params = transcodeParams(
      source: source,
      output: outputPath,
      probe: info,
      window: window,
      spec: spec,
    );
    var video = await platform.transcode(params, onProgress: onProgress);
    var violations = checkTranscoded(video, spec);
    if (violations.isNotEmpty &&
        violations.difference({
          VideoViolation.bitrate,
          VideoViolation.tooLarge,
        }).isEmpty &&
        params.bitrateBps > MediaSpec.fallbackBitrateBps) {
      params = params.withBitrate(MediaSpec.fallbackBitrateBps);
      video = await platform.transcode(params, onProgress: onProgress);
      violations = checkTranscoded(video, spec);
    }
    if (violations.isNotEmpty) {
      throw VideoException(
        VideoErrorCode.outputInvalid,
        violations.map((v) => v.name).join(','),
      );
    }
    final atMs = posterTimeMs(video.durationMs);
    final posterSize = fitLongSide(
      video.width,
      video.height,
      spec.posterMaxLongSide,
    );
    final thumbSize = fitLongSide(
      video.width,
      video.height,
      spec.thumbMaxLongSide,
    );
    final poster = await encoder(
      await platform.frameRgba(
        video.path,
        atMs: atMs,
        width: posterSize.width,
        height: posterSize.height,
      ),
      posterSize.width,
      posterSize.height,
      maxBytes: spec.posterMaxBytes,
      quality: MediaSpec.posterQuality,
    );
    final thumb = await encoder(
      await platform.frameRgba(
        video.path,
        atMs: atMs,
        width: thumbSize.width,
        height: thumbSize.height,
      ),
      thumbSize.width,
      thumbSize.height,
      maxBytes: spec.thumbMaxBytes,
      quality: MediaSpec.thumbQuality,
    );
    return PreparedVideo(
      video: video,
      poster: poster,
      posterWidth: posterSize.width,
      posterHeight: posterSize.height,
      posterThumb: thumb,
      posterThumbWidth: thumbSize.width,
      posterThumbHeight: thumbSize.height,
    );
  }
}
