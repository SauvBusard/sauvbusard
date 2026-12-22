import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/observations/video_playback.dart';
import 'package:video_player/video_player.dart';

class _FakeController extends VideoPlayerController {
  _FakeController({this.fail = false}) : super.networkUrl(Uri.parse('https://example.test/v.mp4'));

  final bool fail;
  double? volume;
  bool disposed = false;

  @override
  Future<void> initialize() async {
    if (fail) throw StateError('boom');
    value = const VideoPlayerValue(
      duration: Duration(seconds: 12),
      size: Size(16, 9),
      isInitialized: true,
    );
  }

  @override
  Future<void> setVolume(double v) async => volume = v;

  @override
  Future<void> setLooping(bool looping) async {}

  @override
  Future<void> play() async => value = value.copyWith(isPlaying: true);

  @override
  Future<void> pause() async => value = value.copyWith(isPlaying: false);

  @override
  Future<void> seekTo(Duration position) async => value = value.copyWith(position: position);

  @override
  Future<void> dispose() async {
    disposed = true;
    super.dispose();
  }
}

void main() {
  test('initializes muted, plays, pauses and seeks without autoplay', () async {
    final fake = _FakeController();
    final playback = PlatformVideoPlayback(controllerFactory: (_) => fake);
    await playback.initialize('https://example.test/v.mp4');
    expect(playback.value.initialized, isTrue);
    expect(playback.value.playing, isFalse);
    expect(playback.value.duration, const Duration(seconds: 12));
    expect(fake.volume, 0);
    await playback.play();
    expect(playback.value.playing, isTrue);
    await playback.seekTo(const Duration(seconds: 4));
    expect(playback.value.position, const Duration(seconds: 4));
    await playback.pause();
    expect(playback.value.playing, isFalse);
    playback.dispose();
    expect(fake.disposed, isTrue);
  });

  test('a failing source ends in the error state and releases the controller', () async {
    final fake = _FakeController(fail: true);
    final playback = PlatformVideoPlayback(controllerFactory: (_) => fake);
    await playback.initialize('https://example.test/v.mp4');
    expect(playback.value.failed, isTrue);
    expect(playback.value.initialized, isFalse);
    expect(fake.disposed, isTrue);
    playback.dispose();
  });

  test('picks a network controller for urls and a file controller for paths', () {
    final network = defaultVideoController('https://example.test/v.mp4');
    final file = defaultVideoController('/data/videos/a.mp4');
    expect(network.dataSourceType, DataSourceType.network);
    expect(file.dataSourceType, DataSourceType.file);
    network.dispose();
    file.dispose();
  });
}
