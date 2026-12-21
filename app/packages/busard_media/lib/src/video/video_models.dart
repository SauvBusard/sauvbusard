import 'dart:typed_data';

enum VideoErrorCode {
  unsupportedPlatform,
  unsupportedInput,
  tooShort,
  tooLong,
  hdrUnsupported,
  busy,
  cancelled,
  encoderFailed,
  outputInvalid,
}

class VideoException implements Exception {
  const VideoException(this.code, [this.detail]);

  final VideoErrorCode code;
  final String? detail;

  @override
  String toString() =>
      'VideoException(${code.name}${detail == null ? '' : ', $detail'})';
}

class VideoProbe {
  const VideoProbe({
    required this.durationMs,
    required this.width,
    required this.height,
    this.rotation = 0,
    this.frameRate = 0,
    this.isHdr = false,
    this.hasAudio = false,
  });

  factory VideoProbe.fromMap(Map<Object?, Object?> map) => VideoProbe(
    durationMs: (map['durationMs'] as num).toInt(),
    width: (map['width'] as num).toInt(),
    height: (map['height'] as num).toInt(),
    rotation: (map['rotation'] as num? ?? 0).toInt(),
    frameRate: (map['frameRate'] as num? ?? 0).toDouble(),
    isHdr: map['isHdr'] as bool? ?? false,
    hasAudio: map['hasAudio'] as bool? ?? false,
  );

  final int durationMs;
  final int width;
  final int height;
  final int rotation;
  final double frameRate;
  final bool isHdr;
  final bool hasAudio;
}

class TranscodeParams {
  const TranscodeParams({
    required this.source,
    required this.output,
    required this.startMs,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.frameRate,
    required this.bitrateBps,
    required this.keyFrameIntervalS,
  });

  final String source;
  final String output;
  final int startMs;
  final int durationMs;
  final int width;
  final int height;
  final int frameRate;
  final int bitrateBps;
  final int keyFrameIntervalS;

  TranscodeParams withBitrate(int bitrate) => TranscodeParams(
    source: source,
    output: output,
    startMs: startMs,
    durationMs: durationMs,
    width: width,
    height: height,
    frameRate: frameRate,
    bitrateBps: bitrate,
    keyFrameIntervalS: keyFrameIntervalS,
  );

  Map<String, Object> toMap() => {
    'source': source,
    'output': output,
    'startMs': startMs,
    'durationMs': durationMs,
    'width': width,
    'height': height,
    'frameRate': frameRate,
    'bitrateBps': bitrateBps,
    'keyFrameIntervalS': keyFrameIntervalS,
  };
}

class TranscodedVideo {
  const TranscodedVideo({
    required this.path,
    required this.bytes,
    required this.durationMs,
    required this.width,
    required this.height,
  });

  factory TranscodedVideo.fromMap(Map<Object?, Object?> map) => TranscodedVideo(
    path: map['path']! as String,
    bytes: (map['bytes']! as num).toInt(),
    durationMs: (map['durationMs']! as num).toInt(),
    width: (map['width']! as num).toInt(),
    height: (map['height']! as num).toInt(),
  );

  final String path;
  final int bytes;
  final int durationMs;
  final int width;
  final int height;
}

class PreparedVideo {
  const PreparedVideo({
    required this.video,
    required this.poster,
    required this.posterWidth,
    required this.posterHeight,
    required this.posterThumb,
    required this.posterThumbWidth,
    required this.posterThumbHeight,
  });

  final TranscodedVideo video;
  final Uint8List poster;
  final int posterWidth;
  final int posterHeight;
  final Uint8List posterThumb;
  final int posterThumbWidth;
  final int posterThumbHeight;
}
