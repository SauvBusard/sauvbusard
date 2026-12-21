import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/device/providers.dart';

@immutable
class VideoPlaybackValue {
  const VideoPlaybackValue({
    this.initialized = false,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.failed = false,
  });

  final bool initialized;
  final bool playing;
  final Duration position;
  final Duration duration;
  final bool failed;

  VideoPlaybackValue copyWith({
    bool? initialized,
    bool? playing,
    Duration? position,
    Duration? duration,
    bool? failed,
  }) => VideoPlaybackValue(
    initialized: initialized ?? this.initialized,
    playing: playing ?? this.playing,
    position: position ?? this.position,
    duration: duration ?? this.duration,
    failed: failed ?? this.failed,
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
    value = value.copyWith(failed: true);
  }

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seekTo(Duration position) async {}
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
  return UnavailableVideoPlayback.new;
});
