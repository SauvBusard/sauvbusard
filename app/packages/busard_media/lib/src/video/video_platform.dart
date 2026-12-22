import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'video_models.dart';

abstract interface class VideoPlatform {
  Future<bool> isSupported();

  Future<VideoProbe> probe(String source);

  Future<TranscodedVideo> transcode(
    TranscodeParams params, {
    void Function(double progress)? onProgress,
  });

  Future<void> cancel();

  Future<Uint8List> frameRgba(
    String path, {
    required int atMs,
    required int width,
    required int height,
  });
}

class MethodChannelVideoPlatform implements VideoPlatform {
  const MethodChannelVideoPlatform();

  static const _methods = MethodChannel('org.sauvbusard.busard_media/video');
  static const _progress = EventChannel('org.sauvbusard.busard_media/progress');

  static bool get _nativeTarget =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<bool> isSupported() async => _nativeTarget;

  @override
  Future<VideoProbe> probe(String source) async {
    final map = await _call<Map<Object?, Object?>>('probe', {'source': source});
    return VideoProbe.fromMap(map);
  }

  @override
  Future<TranscodedVideo> transcode(
    TranscodeParams params, {
    void Function(double progress)? onProgress,
  }) async {
    final subscription = onProgress == null
        ? null
        : _progress.receiveBroadcastStream().listen(
            (event) => onProgress((event as num).toDouble()),
            onError: (_) {},
          );
    try {
      final map = await _call<Map<Object?, Object?>>(
        'transcode',
        params.toMap(),
      );
      return TranscodedVideo.fromMap(map);
    } finally {
      await subscription?.cancel();
    }
  }

  @override
  Future<void> cancel() async {
    if (_nativeTarget) {
      await _methods.invokeMethod<void>('cancel');
    }
  }

  @override
  Future<Uint8List> frameRgba(
    String path, {
    required int atMs,
    required int width,
    required int height,
  }) => _call<Uint8List>('frame', {
    'path': path,
    'atMs': atMs,
    'width': width,
    'height': height,
  });

  Future<T> _call<T>(String method, Map<String, Object> args) async {
    if (!_nativeTarget) {
      throw const VideoException(VideoErrorCode.unsupportedPlatform);
    }
    try {
      final result = await _methods.invokeMethod<T>(method, args);
      if (result == null) {
        throw VideoException(VideoErrorCode.encoderFailed, '$method: null');
      }
      return result;
    } on PlatformException catch (e) {
      final code =
          VideoErrorCode.values.asNameMap()[e.code] ??
          VideoErrorCode.encoderFailed;
      throw VideoException(code, e.message);
    } on MissingPluginException {
      throw const VideoException(VideoErrorCode.unsupportedPlatform);
    }
  }
}
