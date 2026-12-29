import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/sync/media_repository.dart'
    as media
    show LocalVideoPlayback, RemoteVideoPlayback, mediaRepositoryProvider;
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../community/moderation.dart';
import '../community/report_sheet.dart';
import 'observation_view.dart';
import 'observations_keys.dart';
import 'photo_image.dart';
import 'video_playback.dart';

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
  int index = 0,
  int total = 1,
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
        index: index,
        total: total,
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
    required this.reportKey,
    required this.onClose,
    required this.onReport,
    required this.title,
  });

  final String closeKey;
  final String reportKey;
  final VoidCallback onClose;
  final VoidCallback? onReport;
  final String title;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final onMedia = sb.colors.onMedia;
    return Container(
      color: sb.colors.mediaScrim,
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
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Icons.close_rounded, color: onMedia),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: sb.text.label.copyWith(color: onMedia),
                ),
              ),
              if (onReport != null)
                QaId(
                  reportKey,
                  child: SbPressable(
                    onTap: onReport,
                    radius: 24,
                    semanticLabel: t.observations.viewer.report,
                    excludeChildSemantics: true,
                    child: SizedBox(
                      height: 48,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.flag_outlined, size: 22, color: onMedia),
                            const SizedBox(width: 6),
                            Text(
                              t.observations.viewer.report,
                              style: sb.text.label.copyWith(color: onMedia),
                            ),
                          ],
                        ),
                      ),
                    ),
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

const _closeDistance = 140.0;
const _fadeDistance = 320.0;
const _zoomedScale = 2.5;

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
  late final PageController _pages = PageController(
    initialPage: widget.initialIndex,
  );
  late int _index = widget.initialIndex;
  bool _zoomed = false;
  final _pointers = <int>{};
  bool _multiTouch = false;
  double _dx = 0;
  double _dy = 0;
  double _offset = 0;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).pop();

  void _resetDrag() {
    _dx = 0;
    _dy = 0;
    if (_offset != 0) setState(() => _offset = 0);
  }

  void _down(PointerDownEvent event) {
    _pointers.add(event.pointer);
    if (_pointers.length > 1) {
      _multiTouch = true;
      _resetDrag();
    }
  }

  void _move(PointerMoveEvent event) {
    if (_zoomed || _multiTouch || _pointers.length != 1) return;
    _dx += event.delta.dx;
    _dy += event.delta.dy;
    final next = _dy > 0 && _dy > _dx.abs() ? _dy : 0.0;
    if (next != _offset) setState(() => _offset = next);
  }

  void _up(PointerEvent event) {
    _pointers.remove(event.pointer);
    final shouldClose =
        event is PointerUpEvent &&
        !_multiTouch &&
        !_zoomed &&
        _offset > _closeDistance;
    if (_pointers.isEmpty) _multiTouch = false;
    _resetDrag();
    if (shouldClose) _close();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.sb.colors;
    final fade = 1 - (_offset / _fadeDistance).clamp(0.0, 1.0) * 0.6;
    final photo = widget.photos[_index];
    final me = ref.watch(currentUserProvider);
    final reportable = widget.canReport && widget.authorId != me?.id;
    return QaId(
      ObservationsKeys.photoViewerScreen,
      child: Scaffold(
        backgroundColor: colors.mediaBackdrop,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              onPointerDown: _down,
              onPointerMove: _move,
              onPointerUp: _up,
              onPointerCancel: _up,
              child: Transform.translate(
                offset: Offset(0, _offset),
                child: Opacity(
                  opacity: fade,
                  child: PageView.builder(
                    controller: _pages,
                    physics: _zoomed
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    itemCount: widget.photos.length,
                    onPageChanged: (i) => setState(() {
                      _index = i;
                      _zoomed = false;
                    }),
                    itemBuilder: (context, i) => _ZoomablePhoto(
                      photo: widget.photos[i],
                      active: i == _index,
                      label: t.observations.photo_of(
                        n: i + 1,
                        total: widget.photos.length,
                      ),
                      onZoom: (zoomed) {
                        if (i == _index && zoomed != _zoomed) {
                          setState(() => _zoomed = zoomed);
                        }
                      },
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _ViewerBar(
                closeKey: ObservationsKeys.photoViewerClose,
                reportKey: ObservationsKeys.photoViewerReport,
                title: t.observations.photo_of(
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
    required this.active,
    required this.onZoom,
  });

  final PhotoRef photo;
  final String label;
  final bool active;
  final ValueChanged<bool> onZoom;

  @override
  State<_ZoomablePhoto> createState() => _ZoomablePhotoState();
}

class _ZoomablePhotoState extends State<_ZoomablePhoto> {
  final _controller = TransformationController();
  Offset _tap = Offset.zero;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      widget.onZoom(_controller.value.getMaxScaleOnAxis() > 1.01);
    });
  }

  @override
  void didUpdateWidget(_ZoomablePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _controller.value = Matrix4.identity();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_controller.value.getMaxScaleOnAxis() > 1.01) {
      _controller.value = Matrix4.identity();
      return;
    }
    _controller.value = Matrix4.diagonal3Values(_zoomedScale, _zoomedScale, 1)
      ..setTranslationRaw(
        _tap.dx * (1 - _zoomedScale),
        _tap.dy * (1 - _zoomedScale),
        0,
      );
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.label,
      image: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTapDown: (details) => _tap = details.localPosition,
        onDoubleTap: _toggleZoom,
        child: InteractiveViewer(
          transformationController: _controller,
          maxScale: 4,
          child: Center(
            child: PhotoImage(
              photo: widget.photo,
              full: true,
              viewer: true,
              fit: BoxFit.contain,
            ),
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
    this.index = 0,
    this.total = 1,
    this.authorId,
    this.authorPseudonym,
    this.canReport = true,
  });

  final VideoRef video;
  final int index;
  final int total;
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
  bool _remote = false;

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
    _remote = source.startsWith('http');
    await _playback.initialize(source);
    if (!mounted) return;
    setState(() => _preparing = false);
    if (_playback.value.initialized) await _playback.play();
  }

  Future<void> _retry() async {
    setState(() => _missing = false);
    await _start();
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
    final colors = sb.colors;
    final me = ref.watch(currentUserProvider);
    final value = _playback.value;
    final reportable = widget.canReport && widget.authorId != me?.id;
    final failed = (value.failed || _missing) && !_preparing;
    final player = t.observations.player;
    final errorText = value.unsupported
        ? player.unavailable
        : _missing
        ? player.error
        : _remote
        ? player.offline
        : player.unreadable;
    final total = value.duration > Duration.zero
        ? value.duration
        : Duration(seconds: widget.video.seconds);
    final surface = value.initialized ? _playback.surface(context) : null;
    return QaId(
      ObservationsKeys.videoPlayerScreen,
      child: Scaffold(
        backgroundColor: colors.mediaBackdrop,
        body: Stack(
          fit: StackFit.expand,
          children: [
            QaId(
              ObservationsKeys.videoPlayerSurface,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: value.initialized ? _toggle : null,
                child: SizedBox.expand(
                  child:
                      surface ??
                      UrlImage(
                        url:
                            widget.video.urlPoster ??
                            widget.video.urlPosterThumb,
                        fit: BoxFit.contain,
                      ),
                ),
              ),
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
                      decoration: BoxDecoration(
                        color: colors.mediaScrim,
                        shape: BoxShape.circle,
                      ),
                      child: _preparing
                          ? Padding(
                              padding: const EdgeInsets.all(22),
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: colors.onMedia,
                              ),
                            )
                          : Icon(
                              Icons.play_arrow_rounded,
                              color: colors.onMedia,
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
                    color: colors.mediaScrim,
                    borderRadius: BorderRadius.circular(SbRadius.m),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      QaId(
                        ObservationsKeys.videoPlayerError,
                        child: Text(
                          errorText,
                          textAlign: TextAlign.center,
                          style: sb.text.body.copyWith(color: colors.onMedia),
                        ),
                      ),
                      if (!value.unsupported)
                        QaId(
                          ObservationsKeys.videoPlayerRetry,
                          child: SbPressable(
                            onTap: _retry,
                            radius: SbRadius.m,
                            semanticLabel: player.retry,
                            excludeChildSemantics: true,
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: 48,
                                minHeight: 48,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    player.retry,
                                    style: sb.text.label.copyWith(
                                      color: colors.onMedia,
                                      decoration: TextDecoration.underline,
                                      decorationColor: colors.onMedia,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _ViewerBar(
                closeKey: ObservationsKeys.videoPlayerClose,
                reportKey: ObservationsKeys.videoPlayerReport,
                title: t.observations.viewer.video_of(
                  n: widget.index + 1,
                  total: widget.total,
                ),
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
                color: colors.mediaScrim,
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
                              color: colors.onMedia,
                              size: 32,
                            ),
                          ),
                        ),
                        Expanded(
                          child: QaId(
                            ObservationsKeys.videoPlayerSeek,
                            child: MergeSemantics(
                              child: Semantics(
                                label: player.seek,
                                child: SliderTheme(
                                  data: SliderThemeData(
                                    activeTrackColor: colors.onMedia,
                                    inactiveTrackColor: colors.mediaTrack,
                                    thumbColor: colors.onMedia,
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
                                    semanticFormatterCallback: (v) =>
                                        player.position_of(
                                          position: _clock(
                                            Duration(milliseconds: v.round()),
                                          ),
                                          total: _clock(total),
                                        ),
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
                        ),
                        QaId(
                          ObservationsKeys.videoPlayerTime,
                          child: Text(
                            '${_clock(value.position)} / ${_clock(total)}',
                            style: sb.text.mono.copyWith(
                              color: colors.onMedia,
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
                            border: Border.all(color: colors.mediaTrack),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            t.observations.player.no_sound,
                            style: sb.text.caption.copyWith(
                              color: colors.onMedia,
                            ),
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
