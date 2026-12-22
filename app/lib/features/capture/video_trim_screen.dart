import 'dart:async';
import 'dart:ui' as ui;

import 'package:busard_media/busard_media.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'capture_keys.dart';
import 'media/capture_media.dart';

const _frameCount = 8;
const _stepMs = 1000;

class VideoTrimArgs {
  const VideoTrimArgs({required this.path, required this.durationMs});

  final String path;
  final int durationMs;
}

class VideoTrimScreen extends ConsumerStatefulWidget {
  const VideoTrimScreen({super.key, required this.args});

  final VideoTrimArgs args;

  @override
  ConsumerState<VideoTrimScreen> createState() => _VideoTrimScreenState();
}

class _VideoTrimScreenState extends ConsumerState<VideoTrimScreen> {
  final _frames = List<ui.Image?>.filled(_frameCount, null);
  final _failed = List<bool>.filled(_frameCount, false);
  int _startMs = 0;
  bool _disposed = false;

  int get _duration => widget.args.durationMs;

  TrimWindow _window(int startMs) => TrimWindow.at(
    sourceDurationMs: _duration,
    startMs: startMs,
    maxDurationMs: mediaSpec.videoMaxDurationMs,
  );

  @override
  void initState() {
    super.initState();
    _loadFrames();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final f in _frames) {
      f?.dispose();
    }
    super.dispose();
  }

  Future<void> _loadFrames() async {
    final platform = ref.read(captureVideoPipelineProvider).platform;
    for (var i = 0; i < _frameCount; i++) {
      if (_disposed) return;
      try {
        final atMs = ((i + 0.5) * _duration / _frameCount).round();
        final rgba = await platform.frameRgba(
          widget.args.path,
          atMs: atMs,
          width: 96,
          height: 64,
        );
        final completer = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          rgba,
          96,
          64,
          ui.PixelFormat.rgba8888,
          completer.complete,
        );
        final image = await completer.future;
        if (_disposed) {
          image.dispose();
          return;
        }
        setState(() => _frames[i] = image);
      } catch (_) {
        if (_disposed) return;
        setState(() => _failed[i] = true);
      }
    }
  }

  void _setStart(int ms) {
    final next = _window(ms).startMs;
    if (next != _startMs) setState(() => _startMs = next);
  }

  void _nudge(int deltaMs) {
    _setStart(_startMs + deltaMs);
    final w = _window(_startMs);
    SemanticsService.sendAnnouncement(
      View.of(context),
      _semantic(w),
      Directionality.of(context),
    );
  }

  String _clock(int ms) => SbFormat.duration((ms / 1000).round());

  String _semantic(TrimWindow w) => t.videoTrim.window_semantic(
    start: _clock(w.startMs),
    end: _clock(w.endMs),
    seconds: (w.durationMs / 1000).round().toString(),
  );

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final w = _window(_startMs);
    return Scaffold(
      backgroundColor: c.background,
      appBar: SbAppBar.preferred(
        context,
        SbAppBar(
          title: t.videoTrim.title,
          leading: SbLeading.close,
          leadingLabel: t.videoTrim.cancel,
          leadingQaKey: CaptureKeys.trimCancel,
          onLeading: () => context.pop(),
        ),
      ),
      body: QaId(
        CaptureKeys.trimScreen,
        child: ListView(
          padding: EdgeInsets.all(sb.margin),
          children: [
            Text(t.videoTrim.intro, style: sb.text.body),
            const SizedBox(height: 24),
            Text(
              t.videoTrim.window,
              style: sb.text.label.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: 4),
            QaId(
              CaptureKeys.trimDuration,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_clock(w.durationMs), style: sb.text.metric),
                  Text(
                    t.videoTrim.window_value(
                      start: _clock(w.startMs),
                      end: _clock(w.endMs),
                    ),
                    style: sb.text.body.copyWith(fontFamily: sbMonoFamily),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, box) => _Strip(
                width: box.maxWidth,
                frames: _frames,
                failed: _failed,
                failedLabel: t.videoTrim.frame_failed,
                durationMs: _duration,
                window: w,
                semanticLabel: _semantic(w),
                value: _clock(w.startMs),
                nextValue: _clock(_window(_startMs + _stepMs).startMs),
                previousValue: _clock(_window(_startMs - _stepMs).startMs),
                onDrag: (deltaPx) => _setStart(
                  _startMs + (deltaPx / box.maxWidth * _duration).round(),
                ),
                onNudge: _nudge,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  _clock(0),
                  style: sb.text.caption.copyWith(
                    color: c.inkMuted,
                    fontFamily: sbMonoFamily,
                  ),
                ),
                const Spacer(),
                Text(
                  t.videoTrim.total(total: _clock(_duration)),
                  style: sb.text.caption.copyWith(color: c.inkMuted),
                ),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: SbStickyActionBar(
        primary: SbButton(
          label: t.videoTrim.confirm,
          expanded: true,
          qaKey: CaptureKeys.trimConfirm,
          onPressed: () => context.pop(w.startMs),
        ),
      ),
    );
  }
}

class _Strip extends StatelessWidget {
  const _Strip({
    required this.width,
    required this.frames,
    required this.failed,
    required this.failedLabel,
    required this.durationMs,
    required this.window,
    required this.semanticLabel,
    required this.value,
    required this.nextValue,
    required this.previousValue,
    required this.onDrag,
    required this.onNudge,
  });

  final double width;
  final List<ui.Image?> frames;
  final List<bool> failed;
  final String failedLabel;
  final int durationMs;
  final TrimWindow window;
  final String semanticLabel;
  final String value;
  final String nextValue;
  final String previousValue;
  final ValueChanged<double> onDrag;
  final ValueChanged<int> onNudge;

  static const height = 72.0;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final left = width * window.startMs / durationMs;
    final span = width * window.durationMs / durationMs;
    final handleW = sb.target;
    return QaId(
      CaptureKeys.trimStrip,
      child: SizedBox(
        height: height + 16,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 8,
              height: height,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(SbRadius.s),
                child: Row(
                  children: [
                    for (var i = 0; i < frames.length; i++)
                      Expanded(
                        child: frames[i] != null
                            ? RawImage(
                                image: frames[i],
                                fit: BoxFit.cover,
                                height: height,
                              )
                            : ColoredBox(
                                color: c.surfaceSunken,
                                child: failed[i]
                                    ? Center(
                                        child: Icon(
                                          Icons.image_not_supported_outlined,
                                          size: 18,
                                          semanticLabel: failedLabel,
                                          color: c.inkMuted,
                                        ),
                                      )
                                    : const SizedBox.expand(),
                              ),
                      ),
                  ],
                ),
              ),
            ),
            Positioned.fill(
              top: 8,
              bottom: 8,
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _DimPainter(
                    left: left,
                    right: left + span,
                    color: const Color(0x8C000000),
                  ),
                ),
              ),
            ),
            Positioned(
              left: left - 4,
              width: span + 8,
              top: 0,
              height: height + 16,
              child: QaId(
                CaptureKeys.trimWindow,
                child: Focus(
                  onKeyEvent: (_, event) {
                    if (event is KeyUpEvent) return KeyEventResult.ignored;
                    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                      onNudge(-_stepMs);
                      return KeyEventResult.handled;
                    }
                    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                      onNudge(_stepMs);
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Semantics(
                    container: true,
                    label: semanticLabel,
                    value: value,
                    increasedValue: nextValue,
                    decreasedValue: previousValue,
                    onIncrease: () => onNudge(_stepMs),
                    onDecrease: () => onNudge(-_stepMs),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragUpdate: (d) => onDrag(d.delta.dx),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(SbRadius.s),
                          border: Border.all(color: c.accent, width: 4),
                        ),
                        child: Stack(
                          children: [
                            Align(
                              alignment: Alignment.centerLeft,
                              child: QaId(
                                CaptureKeys.trimHandleStart,
                                child: _Grip(width: handleW),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: QaId(
                                CaptureKeys.trimHandleEnd,
                                child: _Grip(width: handleW),
                              ),
                            ),
                          ],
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
    );
  }
}

class _Grip extends StatelessWidget {
  const _Grip({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    return SizedBox(
      width: width,
      height: _Strip.height,
      child: Center(
        child: Container(
          width: 6,
          height: 32,
          decoration: BoxDecoration(
            color: c.accent,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: c.ink, width: 1),
          ),
        ),
      ),
    );
  }
}

class _DimPainter extends CustomPainter {
  const _DimPainter({
    required this.left,
    required this.right,
    required this.color,
  });

  final double left;
  final double right;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    canvas.drawRect(Rect.fromLTRB(0, 0, left, size.height), paint);
    canvas.drawRect(Rect.fromLTRB(right, 0, size.width, size.height), paint);
  }

  @override
  bool shouldRepaint(_DimPainter old) =>
      old.left != left || old.right != right || old.color != color;
}
