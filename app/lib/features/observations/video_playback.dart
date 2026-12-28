import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:video_player/video_player.dart';

import '../../core/device/providers.dart';

@immutable
class VideoPlaybackValue {
  const VideoPlaybackValue({
    this.initialized = false,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.failed = false,
    this.unsupported = false,
  });

  final bool initialized;
  final bool playing;
  final Duration position;
  final Duration duration;
  final bool failed;
  final bool unsupported;

  VideoPlaybackValue copyWith({
    bool? initialized,
    bool? playing,
    Duration? position,
    Duration? duration,
    bool? failed,
    bool? unsupported,
  }) => VideoPlaybackValue(
    initialized: initialized ?? this.initialized,
    playing: playing ?? this.playing,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    failed: failed ?? this.failed,
    unsupported: unsupported ?? this.unsupported,
  );
}

abstract class VideoPlayback extends ValueNotifier<VideoPlaybackValue> {
  VideoPlayback() : super(const VideoPlaybackValue());

  Future<void> initialize(String url);
  Future<void> play();
  Future<void> pause();
  Future<void> seekTo(Duration position);

  Widget? surface(BuildContext context) => null;
}

class UnavailableVideoPlayback extends VideoPlayback {
  @override
  Future<void> initialize(String url) async {
    value = value.copyWith(failed: true, unsupported: true);
  }

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seekTo(Duration position) async {}
}

typedef VideoControllerFactory = VideoPlayerController Function(String source);

VideoPlayerController defaultVideoController(String source) {
  final uri = Uri.tryParse(source);
  if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
    return VideoPlayerController.networkUrl(
      uri,
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
  }
  return VideoPlayerController.file(
    File(source),
    videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
  );
}

class PlatformVideoPlayback extends VideoPlayback {
  PlatformVideoPlayback({VideoControllerFactory? controllerFactory})
    : _factory = controllerFactory ?? defaultVideoController;

  final VideoControllerFactory _factory;
  VideoPlayerController? _controller;
  bool _disposed = false;

  @override
  Future<void> initialize(String url) async {
    await _release();
    final controller = _factory(url);
    _controller = controller;
    try {
      await controller.initialize();
      if (_disposed) return;
      await controller.setVolume(0);
      await controller.setLooping(false);
      controller.addListener(_sync);
      _sync();
    } catch (_) {
      if (_disposed) return;
      await _release();
      value = value.copyWith(initialized: false, failed: true);
    }
  }

  void _sync() {
    final c = _controller;
    if (c == null || _disposed) return;
    final v = c.value;
    if (v.hasError) {
      value = value.copyWith(playing: false, failed: true);
      return;
    }
    value = VideoPlaybackValue(
      initialized: v.isInitialized,
      playing: v.isPlaying,
      position: v.position,
      duration: v.duration,
    );
  }

  @override
  Future<void> play() async => _controller?.play();

  @override
  Future<void> pause() async => _controller?.pause();

  @override
  Future<void> seekTo(Duration position) async => _controller?.seekTo(position);

  @override
  Widget? surface(BuildContext context) {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return null;
    return Center(
      child: AspectRatio(
        aspectRatio: c.value.aspectRatio,
        child: VideoPlayer(c),
      ),
    );
  }

  Future<void> _release() async {
    final c = _controller;
    _controller = null;
    if (c == null) return;
    c.removeListener(_sync);
    await c.dispose();
  }

  @override
  void dispose() {
    _disposed = true;
    final c = _controller;
    _controller = null;
    if (c != null) {
      c.removeListener(_sync);
      unawaited(c.dispose());
    }
    super.dispose();
  }
}

class ScriptedVideoPlayback extends VideoPlayback {
  ScriptedVideoPlayback({this.length = const Duration(seconds: 12)});

  final Duration length;
  Timer? _ticker;

  @override
  Future<void> initialize(String url) async {
    value = value.copyWith(initialized: true, duration: length);
  }

  @override
  Future<void> play() async {
    value = value.copyWith(playing: true);
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final next = value.position + const Duration(milliseconds: 250);
      if (next >= length) {
        _ticker?.cancel();
        value = value.copyWith(playing: false, position: length);
      } else {
        value = value.copyWith(position: next);
      }
    });
  }

  @override
  Future<void> pause() async {
    _ticker?.cancel();
    value = value.copyWith(playing: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    value = value.copyWith(position: position);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}

final videoPlaybackFactoryProvider = Provider<VideoPlayback Function()>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return ScriptedVideoPlayback.new;
  return PlatformVideoPlayback.new;
});
