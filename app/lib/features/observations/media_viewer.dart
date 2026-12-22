import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/sync/media_repository.dart' as media show LocalVideoPlayback, RemoteVideoPlayback, mediaRepositoryProvider;
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../community/moderation.dart';
import '../community/report_sheet.dart';
import 'observation_view.dart';
import 'observations_keys.dart';
import 'photo_image.dart';
import 'video_playback.dart';

const _scrim = Color(0x99000000);

Future<void> openPhotoViewer(
  BuildContext context, {
  required List<PhotoRef> photos,
  required int index,
  String? authorId,
  String? authorPseudonym,
  bool canReport = true,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => PhotoViewerScreen(
        photos: photos,
        initialIndex: index,
        authorId: authorId,
        authorPseudonym: authorPseudonym,
        canReport: canReport,
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

Future<void> openVideoPlayer(
  BuildContext context, {
  required VideoRef video,
  String? authorId,
  String? authorPseudonym,
  bool canReport = true,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: true,
      fullscreenDialog: true,
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (_, _, _) => VideoPlayerScreen(
        video: video,
        authorId: authorId,
        authorPseudonym: authorPseudonym,
        canReport: canReport,
      ),
      transitionsBuilder: (_, animation, _, child) =>
          FadeTransition(opacity: animation, child: child),
    ),
  );
}

class _ViewerBar extends StatelessWidget {
  const _ViewerBar({
    required this.closeKey,
    required this.moreKey,
    required this.reportKey,
    required this.onClose,
    required this.onReport,
    required this.title,
  });

  final String closeKey;
  final String moreKey;
  final String reportKey;
  final VoidCallback onClose;
  final VoidCallback? onReport;
  final String title;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Container(
      color: _scrim,
      child: SafeArea(
        bottom: false,
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              QaId(
                'shell.close',
                child: QaId(
                  closeKey,
                  child: SbPressable(
                    onTap: onClose,
                    radius: 24,
                    semanticLabel: t.observations.viewer.close,
                    excludeChildSemantics: true,
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Icons.close_rounded, color: Colors.white),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: sb.text.label.copyWith(color: Colors.white),
                ),
              ),
              if (onReport != null)
                QaId(
                  moreKey,
                  child: PopupMenuButton<int>(
                    tooltip: t.observations.viewer.more,
                    icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                    style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                    onSelected: (_) => onReport!(),
                    itemBuilder: (_) => [
                      PopupMenuItem<int>(
                        value: 0,
                        height: 48,
                        child: QaId(
                          reportKey,
                          child: Row(
                            children: [
                              Icon(Icons.flag_outlined, size: 22, color: sb.colors.inkMuted),
                              const SizedBox(width: 12),
                              Text(t.observations.viewer.report, style: sb.text.body),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                const SizedBox(width: 48),
            ],
          ),
        ),
      ),
    );
  }
}

class PhotoViewerScreen extends ConsumerStatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.photos,
    required this.initialIndex,
    this.authorId,
    this.authorPseudonym,
    this.canReport = true,
  });

  final List<PhotoRef> photos;
  final int initialIndex;
  final String? authorId;
  final String? authorPseudonym;
  final bool canReport;

  @override
  ConsumerState<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends ConsumerState<PhotoViewerScreen> {
  late final PageController _pages = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;
  bool _zoomed = false;
  double _drag = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  @override
  Widget build(BuildContext context) {
    final photo = widget.photos[_index];
    final me = ref.watch(currentUserProvider);
    final reportable = widget.canReport && widget.authorId != me?.id;
    return QaId(
      ObservationsKeys.photoViewerScreen,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              onPointerMove: (event) {
                if (!_zoomed) _drag += event.delta.dy;
              },
              onPointerUp: (_) {
                final shouldClose = !_zoomed && _drag > 140;
                _drag = 0;
                if (shouldClose) _close();
              },
              onPointerCancel: (_) => _drag = 0,
              child: PageView.builder(
                controller: _pages,
                physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                itemCount: widget.photos.length,
                onPageChanged: (i) => setState(() {
                  _index = i;
                  _zoomed = false;
                }),
                itemBuilder: (context, i) => _ZoomablePhoto(
                  photo: widget.photos[i],
                  label: t.observations.photo_of(n: i + 1, total: widget.photos.length),
                  onZoom: (zoomed) {
                    if (i == _index && zoomed != _zoomed) {
                      setState(() => _zoomed = zoomed);
                    }
                  },
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _ViewerBar(
                closeKey: ObservationsKeys.photoViewerClose,
                moreKey: ObservationsKeys.photoViewerMore,
                reportKey: ObservationsKeys.photoViewerReport,
                title: t.observations.viewer.counter(
                  n: _index + 1,
                  total: widget.photos.length,
                ),
                onClose: _close,
                onReport: reportable
                    ? () => showReportSheet(
                        context,
                        target: ReportTarget.photo,
                        targetId: photo.id,
                        authorId: widget.authorId,
                        authorPseudonym: widget.authorPseudonym,
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    required this.photo,
    required this.label,
    required this.onZoom,
  });

  final PhotoRef photo;
  final String label;
  final ValueChanged<bool> onZoom;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final _controller = TransformationController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      widget.onZoom(_controller.value.getMaxScaleOnAxis() > 1.01);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      image: true,
      child: InteractiveViewer(
        transformationController: _controller,
        maxScale: 4,
        child: Center(
          child: PhotoImage(
            photo: widget.photo,
            full: true,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}

class VideoPlayerScreen extends ConsumerStatefulWidget {
  const VideoPlayerScreen({
    super.key,
    required this.video,
    this.authorId,
    this.authorPseudonym,
    this.canReport = true,
  });

  final VideoRef video;
  final String? authorId;
  final String? authorPseudonym;
  final bool canReport;

  @override
  ConsumerState<VideoPlayerScreen> createState() => _VideoPlayerScreenState();
}

class _VideoPlayerScreenState extends ConsumerState<VideoPlayerScreen> {
  late final VideoPlayback _playback = ref.read(videoPlaybackFactoryProvider)();
  bool _preparing = false;
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    _playback.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _playback.removeListener(_changed);
    _playback.dispose();
    super.dispose();
  }

  Future<String?> _source() async {
    try {
      final playback = await ref
          .read(media.mediaRepositoryProvider)
          .playback(widget.video.id);
      return switch (playback) {
        media.LocalVideoPlayback(:final path) => path,
        media.RemoteVideoPlayback(:final url) => url,
      };
    } on Object {
      final url = widget.video.contentUrl;
      if (url == null || url.startsWith('http')) return url;
      return '${ref.read(appConfigProvider).origin}$url';
    }
  }

  Future<void> _start() async {
    if (_preparing) return;
    if (_playback.value.initialized) {
      await _toggle();
      return;
    }
    setState(() => _preparing = true);
    final source = await _source();
    if (source == null) {
      if (mounted) {
        setState(() {
          _preparing = false;
          _missing = true;
        });
      }
      return;
    }
    await _playback.initialize(source);
    if (!mounted) return;
    setState(() => _preparing = false);
    if (_playback.value.initialized) await _playback.play();
  }

  Future<void> _toggle() async {
    if (_playback.value.playing) {
      await _playback.pause();
    } else {
      if (_playback.value.duration > Duration.zero &&
          _playback.value.position >= _playback.value.duration) {
        await _playback.seekTo(Duration.zero);
      }
      await _playback.play();
    }
  }

  String _clock(Duration d) => SbFormat.duration(d.inSeconds);

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final me = ref.watch(currentUserProvider);
    final value = _playback.value;
    final reportable = widget.canReport && widget.authorId != me?.id;
    final failed = value.failed || _missing;
    final total = value.duration > Duration.zero
        ? value.duration
        : Duration(seconds: widget.video.seconds);
    final surface = value.initialized ? _playback.surface(context) : null;
    return QaId(
      ObservationsKeys.videoPlayerScreen,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            surface ??
                UrlImage(
                  url: widget.video.urlPoster ?? widget.video.urlPosterThumb,
                  fit: BoxFit.contain,
                ),
            if (!value.initialized && !failed)
              Center(
                child: QaId(
                  ObservationsKeys.videoPlayerToggle,
                  child: SbPressable(
                    onTap: _start,
                    radius: 36,
                    semanticLabel: t.observations.player.play,
                    excludeChildSemantics: true,
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: const BoxDecoration(
                        color: _scrim,
                        shape: BoxShape.circle,
                      ),
                      child: _preparing
                          ? const Padding(
                              padding: EdgeInsets.all(22),
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 48,
                            ),
                    ),
                  ),
                ),
              ),
            if (failed)
              Center(
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _scrim,
                    borderRadius: BorderRadius.circular(SbRadius.m),
                  ),
                  child: QaId(
                    ObservationsKeys.videoPlayerError,
                    child: Text(
                      value.failed
                          ? t.observations.player.unavailable
                          : t.observations.player.error,
                      textAlign: TextAlign.center,
                      style: sb.text.body.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _ViewerBar(
                closeKey: ObservationsKeys.videoPlayerClose,
                moreKey: ObservationsKeys.videoPlayerMore,
                reportKey: ObservationsKeys.videoPlayerReport,
                title: '',
                onClose: () => Navigator.of(context).pop(),
                onReport: reportable
                    ? () => showReportSheet(
                        context,
                        target: ReportTarget.video,
                        targetId: widget.video.id,
                        authorId: widget.authorId,
                        authorPseudonym: widget.authorPseudonym,
                      )
                    : null,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                color: _scrim,
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
                    child: Row(
                      children: [
                        SbPressable(
                          onTap: value.initialized ? _toggle : _start,
                          radius: 24,
                          semanticLabel: value.playing
                              ? t.observations.player.pause
                              : t.observations.player.play,
                          excludeChildSemantics: true,
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(
                              value.playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 32,
                            ),
                          ),
                        ),
                        Expanded(
                          child: QaId(
                            ObservationsKeys.videoPlayerSeek,
                            child: Semantics(
                              label: t.observations.player.seek,
                              child: SliderTheme(
                                data: SliderThemeData(
                                  activeTrackColor: Colors.white,
                                  inactiveTrackColor: const Color(0x55FFFFFF),
                                  thumbColor: Colors.white,
                                  thumbShape: const RoundSliderThumbShape(
                                    enabledThumbRadius: 12,
                                  ),
                                  overlayShape: const RoundSliderOverlayShape(
                                    overlayRadius: 24,
                                  ),
                                ),
                                child: Slider(
                                  value: total.inMilliseconds == 0
                                      ? 0
                                      : value.position.inMilliseconds
                                            .clamp(0, total.inMilliseconds)
                                            .toDouble(),
                                  max: total.inMilliseconds == 0
                                      ? 1
                                      : total.inMilliseconds.toDouble(),
                                  onChanged: value.initialized
                                      ? (v) => _playback.seekTo(
                                          Duration(milliseconds: v.round()),
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),
                        ),
                        QaId(
                          ObservationsKeys.videoPlayerTime,
                          child: Text(
                            '${_clock(value.position)} / ${_clock(total)}',
                            style: sb.text.mono.copyWith(
                              color: Colors.white,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white70),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            t.observations.player.no_sound,
                            style: sb.text.caption.copyWith(color: Colors.white),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
