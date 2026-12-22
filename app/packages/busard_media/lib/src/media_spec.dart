import 'dart:math' as math;

class MediaSpec {
  const MediaSpec({
    this.photoMaxLongSide = 2048,
    this.photoMinShortSide = 64,
    this.photoMaxBytes = 1572864,
    this.thumbMaxLongSide = 400,
    this.thumbMaxBytes = 102400,
    this.posterMaxLongSide = 1280,
    this.posterMaxBytes = 307200,
    this.videoMaxLongSide = 1920,
    this.videoMaxShortSide = 1080,
    this.videoMaxFps = 30,
    this.videoMinDurationMs = 1000,
    this.videoMaxDurationMs = 30000,
    this.videoTargetBitrateBps = 3000000,
    this.videoMaxBitrateBps = 4000000,
    this.videoMaxBytes = 16777216,
  });

  final int photoMaxLongSide;
  final int photoMinShortSide;
  final int photoMaxBytes;
  final int thumbMaxLongSide;
  final int thumbMaxBytes;
  final int posterMaxLongSide;
  final int posterMaxBytes;
  final int videoMaxLongSide;
  final int videoMaxShortSide;
  final int videoMaxFps;
  final int videoMinDurationMs;
  final int videoMaxDurationMs;
  final int videoTargetBitrateBps;
  final int videoMaxBitrateBps;
  final int videoMaxBytes;

  static const durationToleranceMs = 500;
  static const fallbackBitrateBps = 2000000;
  static const keyFrameIntervalS = 2;
  static const photoQuality = 85;
  static const thumbQuality = 80;
  static const posterQuality = 85;
  static const minQuality = 50;
}

class Size2 {
  const Size2(this.width, this.height);

  final int width;
  final int height;

  int get longSide => math.max(width, height);
  int get shortSide => math.min(width, height);

  @override
  bool operator ==(Object other) =>
      other is Size2 && other.width == width && other.height == height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => '${width}x$height';
}

Size2 fitLongSide(int width, int height, int maxLongSide) {
  _checkPositive(width, height);
  final long = math.max(width, height);
  if (long <= maxLongSide) {
    return Size2(width, height);
  }
  final scale = maxLongSide / long;
  return Size2(
    width >= height ? maxLongSide : math.max(1, (width * scale).round()),
    width >= height ? math.max(1, (height * scale).round()) : maxLongSide,
  );
}

Size2 fitVideoBox(
  int width,
  int height, {
  int maxLong = 1920,
  int maxShort = 1080,
}) {
  _checkPositive(width, height);
  final long = math.max(width, height);
  final short = math.min(width, height);
  final scale = math.min(1.0, math.min(maxLong / long, maxShort / short));
  int even(double v) => math.max(2, (v / 2).floor() * 2);
  return Size2(even(width * scale), even(height * scale));
}

void _checkPositive(int width, int height) {
  if (width <= 0 || height <= 0) {
    throw ArgumentError('Dimensions invalides : ${width}x$height');
  }
}
