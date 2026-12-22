import 'dart:math' as math;

import '../media_spec.dart';
import 'video_models.dart';

class TrimWindow {
  const TrimWindow._(this.startMs, this.durationMs);

  factory TrimWindow.at({
    required int sourceDurationMs,
    required int startMs,
    int maxDurationMs = 30000,
  }) {
    if (sourceDurationMs <= 0) {
      throw ArgumentError.value(sourceDurationMs, 'sourceDurationMs');
    }
    final length = math.min(sourceDurationMs, maxDurationMs);
    final start = startMs.clamp(0, sourceDurationMs - length);
    return TrimWindow._(start, length);
  }

  final int startMs;
  final int durationMs;

  int get endMs => startMs + durationMs;

  bool needsTrim(int sourceDurationMs) => durationMs < sourceDurationMs;

  @override
  bool operator ==(Object other) =>
      other is TrimWindow &&
      other.startMs == startMs &&
      other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(startMs, durationMs);

  @override
  String toString() => 'TrimWindow($startMs, $durationMs)';
}

int targetFrameRate(double sourceFrameRate, int maxFps) {
  if (sourceFrameRate <= 0 || sourceFrameRate.isNaN) {
    return maxFps;
  }
  return math.min(maxFps, sourceFrameRate.round());
}

int posterTimeMs(int durationMs) => math.min(1000, durationMs ~/ 2);

void checkSource(VideoProbe probe, TrimWindow window, MediaSpec spec) {
  if (probe.width <= 0 || probe.height <= 0 || probe.durationMs <= 0) {
    throw const VideoException(VideoErrorCode.unsupportedInput);
  }
  if (window.durationMs < spec.videoMinDurationMs) {
    throw VideoException(VideoErrorCode.tooShort, '${window.durationMs} ms');
  }
  if (window.durationMs > spec.videoMaxDurationMs) {
    throw VideoException(VideoErrorCode.tooLong, '${window.durationMs} ms');
  }
}

TranscodeParams transcodeParams({
  required String source,
  required String output,
  required VideoProbe probe,
  required TrimWindow window,
  MediaSpec spec = const MediaSpec(),
}) {
  final size = fitVideoBox(
    probe.width,
    probe.height,
    maxLong: spec.videoMaxLongSide,
    maxShort: spec.videoMaxShortSide,
  );
  return TranscodeParams(
    source: source,
    output: output,
    startMs: window.startMs,
    durationMs: window.durationMs,
    width: size.width,
    height: size.height,
    frameRate: targetFrameRate(probe.frameRate, spec.videoMaxFps),
    bitrateBps: spec.videoTargetBitrateBps,
    keyFrameIntervalS: MediaSpec.keyFrameIntervalS,
  );
}

enum VideoViolation { tooLarge, tooShort, tooLong, dimensions, bitrate }

int averageBitrateBps(int bytes, int durationMs) =>
    durationMs <= 0 ? 0 : (bytes * 8 * 1000 / durationMs).ceil();

Set<VideoViolation> checkTranscoded(TranscodedVideo video, MediaSpec spec) {
  final long = math.max(video.width, video.height);
  final short = math.min(video.width, video.height);
  return {
    if (video.bytes > spec.videoMaxBytes) VideoViolation.tooLarge,
    if (video.durationMs < spec.videoMinDurationMs) VideoViolation.tooShort,
    if (video.durationMs >
        spec.videoMaxDurationMs + MediaSpec.durationToleranceMs)
      VideoViolation.tooLong,
    if (long > spec.videoMaxLongSide || short > spec.videoMaxShortSide)
      VideoViolation.dimensions,
    if (averageBitrateBps(video.bytes, video.durationMs) >
        spec.videoMaxBitrateBps)
      VideoViolation.bitrate,
  };
}
