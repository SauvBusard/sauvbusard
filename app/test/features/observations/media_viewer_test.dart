import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sauvbusard/app/app_config.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/media_repository.dart'
    as media
    show mediaRepositoryProvider;
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/observations/media_viewer.dart';
import 'package:sauvbusard/features/observations/observation_detail_controller.dart';
import 'package:sauvbusard/features/observations/observation_view.dart';
import 'package:sauvbusard/features/observations/video_playback.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';

Finder _qa(String id) => find.byKey(ValueKey<String>(id));

final Uint8List _png = Uint8List.fromList(
  img.encodePng(img.Image(width: 8, height: 8)),
);

class _Launcher extends StatelessWidget {
  const _Launcher({required this.open});

  final void Function(BuildContext) open;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => open(context),
        child: const Text('open'),
      ),
    ),
  );
}

Widget _app(Widget home, {List<Override> overrides = const []}) {
  LocaleSettings.setLocale(AppLocale.fr);
  return TranslationProvider(
    child: ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(fakeDevice: true)),
        currentUserProvider.overrideWithValue(null),
        ...overrides,
      ],
      child: MaterialApp(theme: themeFor(SbMode.light), home: home),
    ),
  );
}

const _photos = [
  PhotoRef(id: 'p1', urlThumb: '/t1', urlFull: '/f1'),
  PhotoRef(id: 'p2', urlThumb: '/t2', urlFull: '/f2'),
  PhotoRef(id: 'p3', urlThumb: '/t3', urlFull: '/f3'),
];

Widget _photoApp({
  int index = 0,
  required Future<Uint8List> Function(String url) bytes,
}) => _app(
  _Launcher(
    open: (context) => openPhotoViewer(
      context,
      photos: _photos,
      index: index,
      authorId: 'someone',
      authorPseudonym: 'obs_bruno',
    ),
  ),
  overrides: [photoBytesProvider.overrideWith((ref, url) => bytes(url))],
);

TransformationController _transform(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byType(InteractiveViewer).first)
    .transformationController!;

class _FailingPlayback extends VideoPlayback {
  int attempts = 0;

  @override
  Future<void> initialize(String url) async {
    attempts++;
    value = value.copyWith(failed: true);
  }

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seekTo(Duration position) async {}
}

const _video = VideoRef(
  id: 'v1',
  durationMs: 65000,
  contentUrl: 'https://example.test/v.mp4',
);

Widget _videoApp(VideoPlayback Function() factory, {VideoRef video = _video}) =>
    _app(
      VideoPlayerScreen(video: video, authorId: 'someone'),
      overrides: [
        videoPlaybackFactoryProvider.overrideWithValue(factory),
        media.mediaRepositoryProvider.overrideWith(
          (ref) => throw StateError('offline'),
        ),
      ],
    );

void main() {
  setUpAll(loadBundledFonts);

  group('photo viewer', () {
    testWidgets(
      'titles the page with its position and offers a labelled report button',
      (tester) async {
        await tester.pumpWidget(_photoApp(index: 1, bytes: (_) async => _png));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Photo 2 sur 3'), findsOneWidget);
        expect(find.text('Signaler'), findsOneWidget);
        expect(
          tester.getSize(_qa('photo_viewer.report')).height,
          greaterThanOrEqualTo(48),
        );
        expect(_qa('photo_viewer.more'), findsNothing);
      },
    );

    testWidgets(
      'double tap zooms to 2.5x around the tap and resets, also when paging',
      (tester) async {
        await tester.pumpWidget(_photoApp(bytes: (_) async => _png));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final target =
            tester.getCenter(find.byType(InteractiveViewer).first) +
            const Offset(60, 40);
        Future<void> doubleTap() async {
          await tester.tapAt(target);
          await tester.pump(const Duration(milliseconds: 50));
          await tester.tapAt(target);
          await tester.pumpAndSettle();
        }

        await doubleTap();
        final zoomed = _transform(tester).value;
        expect(zoomed.getMaxScaleOnAxis(), closeTo(2.5, 0.01));
        final local = tester.getTopLeft(find.byType(InteractiveViewer).first);
        final point = target - local;
        expect(zoomed.getTranslation().x, closeTo(point.dx * (1 - 2.5), 0.5));
        expect(zoomed.getTranslation().y, closeTo(point.dy * (1 - 2.5), 0.5));

        await doubleTap();
        expect(_transform(tester).value.getMaxScaleOnAxis(), closeTo(1, 0.001));

        await doubleTap();
        expect(
          _transform(tester).value.getMaxScaleOnAxis(),
          closeTo(2.5, 0.01),
        );
        await tester.tap(_qa('photo_viewer.close'));
        await tester.pumpAndSettle();
        expect(_qa('photo_viewer.screen'), findsNothing);
      },
    );

    testWidgets(
      'a downward drag moves the page, fades it and dismisses past the threshold',
      (tester) async {
        await tester.pumpWidget(_photoApp(bytes: (_) async => _png));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final gesture = await tester.startGesture(
          tester.getCenter(find.byType(PageView)),
        );
        await gesture.moveBy(const Offset(0, 80));
        await tester.pump();
        final moved = tester.widget<Transform>(
          find
              .descendant(
                of: _qa('photo_viewer.screen'),
                matching: find.byType(Transform),
              )
              .first,
        );
        expect(moved.transform.getTranslation().y, greaterThan(40));
        final opacity = tester.widget<Opacity>(
          find
              .descendant(
                of: _qa('photo_viewer.screen'),
                matching: find.byType(Opacity),
              )
              .first,
        );
        expect(opacity.opacity, lessThan(1));
        await gesture.moveBy(const Offset(0, 120));
        await gesture.up();
        await tester.pumpAndSettle();
        expect(_qa('photo_viewer.screen'), findsNothing);
      },
    );

    testWidgets(
      'a short drag springs back and a two finger drag never dismisses',
      (tester) async {
        await tester.pumpWidget(_photoApp(bytes: (_) async => _png));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        final center = tester.getCenter(find.byType(PageView));
        final short = await tester.startGesture(center);
        await short.moveBy(const Offset(0, 60));
        await short.up();
        await tester.pumpAndSettle();
        expect(_qa('photo_viewer.screen'), findsOneWidget);

        final first = await tester.startGesture(center);
        final second = await tester.startGesture(
          center + const Offset(80, 0),
          pointer: 2,
        );
        await first.moveBy(const Offset(0, 300));
        await second.moveBy(const Offset(0, 300));
        await first.up();
        await second.up();
        await tester.pumpAndSettle();
        expect(_qa('photo_viewer.screen'), findsOneWidget);
      },
    );

    testWidgets('a zoomed photo is not dismissed by a downward drag', (
      tester,
    ) async {
      await tester.pumpWidget(_photoApp(bytes: (_) async => _png));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final target = tester.getCenter(find.byType(InteractiveViewer).first);
      await tester.tapAt(target);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(target);
      await tester.pumpAndSettle();
      await tester.dragFrom(target, const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(_qa('photo_viewer.screen'), findsOneWidget);
    });

    testWidgets(
      'while the full photo loads the thumbnail shows with a progress indicator',
      (tester) async {
        await tester.pumpWidget(
          _photoApp(
            bytes: (url) => url == '/t1'
                ? Future.value(_png)
                : Future<Uint8List>.delayed(
                    const Duration(seconds: 5),
                    () => _png,
                  ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.byType(Image), findsOneWidget);
        await tester.pump(const Duration(seconds: 6));
        expect(find.byType(CircularProgressIndicator), findsNothing);
      },
    );

    testWidgets(
      'an offline failure says so and Réessayer loads the photo again',
      (tester) async {
        var calls = 0;
        await tester.pumpWidget(
          _photoApp(
            bytes: (url) async {
              if (url == '/f1' && ++calls == 1) {
                throw DioException(
                  requestOptions: RequestOptions(path: url),
                  type: DioExceptionType.connectionError,
                );
              }
              return _png;
            },
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text('Photo indisponible hors ligne'), findsOneWidget);
        expect(
          tester.getSize(_qa('photo_viewer.retry')).height,
          greaterThanOrEqualTo(48),
        );
        await tester.tap(_qa('photo_viewer.retry'));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(find.text('Photo indisponible hors ligne'), findsNothing);
        expect(calls, 2);
      },
    );
  });

  group('video player', () {
    testWidgets(
      'titles the page, toggles on a tap of the picture and exposes the time',
      (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(_videoApp(ScriptedVideoPlayback.new));
        expect(find.text('Vidéo 1 sur 1'), findsOneWidget);
        await tester.tap(_qa('video_player.toggle'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
        await tester.tap(_qa('video_player.surface'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
        await tester.tap(_qa('video_player.surface'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
        expect(
          tester.getSemantics(find.byType(Slider)).getSemanticsData().value,
          matches(RegExp(r'^0:\d\d sur 0:12$')),
        );
        await tester.tap(_qa('video_player.surface'));
        await tester.pumpAndSettle();
        handle.dispose();
      },
    );

    testWidgets(
      'a network failure asks to reconnect and Réessayer tries again',
      (tester) async {
        late _FailingPlayback playback;
        await tester.pumpWidget(_videoApp(() => playback = _FailingPlayback()));
        await tester.tap(_qa('video_player.toggle'));
        await tester.pumpAndSettle();
        expect(
          find.text('Vidéo non téléchargée : reconnectez-vous pour la lire'),
          findsOneWidget,
        );
        expect(
          tester.getSize(_qa('video_player.retry')).height,
          greaterThanOrEqualTo(48),
        );
        await tester.tap(_qa('video_player.retry'));
        await tester.pumpAndSettle();
        expect(playback.attempts, 2);
      },
    );

    testWidgets(
      'a platform without playback keeps its own message and no retry',
      (tester) async {
        await tester.pumpWidget(_videoApp(UnavailableVideoPlayback.new));
        await tester.tap(_qa('video_player.toggle'));
        await tester.pumpAndSettle();
        expect(
          find.text("La lecture n'est pas disponible sur cet appareil"),
          findsOneWidget,
        );
        expect(_qa('video_player.retry'), findsNothing);
      },
    );

    testWidgets(
      'a video without a source says it is not available yet and offers a retry',
      (tester) async {
        await tester.pumpWidget(
          _videoApp(
            ScriptedVideoPlayback.new,
            video: const VideoRef(id: 'v2', durationMs: 5000),
          ),
        );
        await tester.tap(_qa('video_player.toggle'));
        await tester.pumpAndSettle();
        expect(
          find.text(
            "Lecture impossible : la vidéo n'est pas encore disponible",
          ),
          findsOneWidget,
        );
        expect(_qa('video_player.retry'), findsOneWidget);
      },
    );
  });
}
