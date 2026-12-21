import 'dart:io';
import 'dart:typed_data';

import 'package:busard_media/busard_media.dart';

class FakeVideoPlatform implements VideoPlatform {
  FakeVideoPlatform({this.supported = true, this.transcodeDelay = Duration.zero});

  final bool supported;
  final Duration transcodeDelay;
  VideoErrorCode? failNext;
  int cancelCount = 0;
  bool _cancelled = false;

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<VideoProbe> probe(String source) async {
    if (!supported) {
      throw const VideoException(VideoErrorCode.unsupportedPlatform);
    }
    return VideoProbe(
      durationMs: source.contains('_45s') ? 45000 : 12000,
      width: 1920,
      height: 1080,
      frameRate: 30,
    );
  }

  @override
  Future<TranscodedVideo> transcode(
    TranscodeParams params, {
    void Function(double progress)? onProgress,
  }) async {
    _cancelled = false;
    final code = failNext;
    if (code != null) {
      failNext = null;
      throw VideoException(code);
    }
    onProgress?.call(0.5);
    if (transcodeDelay > Duration.zero) await Future<void>.delayed(transcodeDelay);
    if (_cancelled) throw const VideoException(VideoErrorCode.cancelled);
    final data = await File(params.source).readAsBytes();
    await File(params.output).writeAsBytes(data);
    onProgress?.call(1);
    return TranscodedVideo(
      path: params.output,
      bytes: data.length,
      durationMs: params.durationMs,
      width: params.width,
      height: params.height,
    );
  }

  @override
  Future<void> cancel() async {
    cancelCount++;
    _cancelled = true;
  }

  @override
  Future<Uint8List> frameRgba(
    String path, {
    required int atMs,
    required int width,
    required int height,
  }) async {
    final rgba = Uint8List(width * height * 4);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = (y * width + x) * 4;
        rgba[i] = 70 + (x * 120 ~/ width);
        rgba[i + 1] = 110 + (y * 80 ~/ height);
        rgba[i + 2] = 150 + ((x + y + atMs ~/ 100) % 40);
        rgba[i + 3] = 255;
      }
    }
    return rgba;
  }
}
