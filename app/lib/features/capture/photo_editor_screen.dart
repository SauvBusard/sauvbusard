import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../core/device/photo_failure.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'capture_keys.dart';
import 'media/capture_media.dart';
import 'media/image_intake_text.dart';

const brightnessRange = 50.0;
const _minCropFraction = 0.1;

ColorFilter brightnessFilter(double percent) {
  final f = 1 + percent / 100;
  return ColorFilter.matrix(<double>[
    f, 0, 0, 0, 0, //
    0, f, 0, 0, 0,
    0, 0, f, 0, 0,
    0, 0, 0, 1, 0,
  ]);
}

class PhotoEditJob {
  const PhotoEditJob({
    required this.photo,
    this.turns = 0,
    this.crop,
    this.brightness = 0,
  });

  final DecodedPhoto photo;
  final int turns;
  final List<double>? crop;
  final double brightness;
}

DecodedPhoto applyPhotoEdits(PhotoEditJob job) {
  var image = img.Image.fromBytes(
    width: job.photo.width,
    height: job.photo.height,
    bytes: job.photo.rgba.buffer,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  );
  final turns = job.turns % 4;
  if (turns != 0) image = img.copyRotate(image, angle: turns * 90);
  final crop = job.crop;
  if (crop != null) {
    final x = (crop[0] * image.width).round().clamp(0, image.width - 1);
    final y = (crop[1] * image.height).round().clamp(0, image.height - 1);
    final w = ((crop[2] - crop[0]) * image.width).round().clamp(
      1,
      image.width - x,
    );
    final h = ((crop[3] - crop[1]) * image.height).round().clamp(
      1,
      image.height - y,
    );
    image = img.copyCrop(image, x: x, y: y, width: w, height: h);
  }
  if (job.brightness != 0) {
    image = img.adjustColor(image, brightness: 1 + job.brightness / 100);
  }
  return DecodedPhoto(
    rgba: Uint8List.fromList(image.toUint8List()),
    width: image.width,
    height: image.height,
  );
}

Future<ui.Image> _imageOf(DecodedPhoto photo) {
  final completer = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    photo.rgba,
    photo.width,
    photo.height,
    ui.PixelFormat.rgba8888,
    completer.complete,
  );
  return completer.future;
}

class PhotoEditorScreen extends ConsumerStatefulWidget {
  const PhotoEditorScreen({super.key, required this.source});

  final DecodedPhoto source;

  @override
  ConsumerState<PhotoEditorScreen> createState() => _PhotoEditorScreenState();
}

class _PhotoEditorScreenState extends ConsumerState<PhotoEditorScreen> {
  late DecodedPhoto _photo = widget.source;
  ui.Image? _image;
  int _turns = 0;
  double _brightness = 0;
  bool _showBrightness = false;
  bool _cropping = false;
  bool _busy = false;
  bool _failed = false;
  String? _failureCode;
  Rect _crop = const Rect.fromLTRB(0.1, 0.1, 0.9, 0.9);

  @override
  void initState() {
    super.initState();
    _show(_photo);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  void _fail(Object error, StackTrace stack) {
    final failure = recordImageFailure(ref, error, stage: PhotoStage.edit, stack: stack);
    if (mounted) {
      setState(() {
        _failed = true;
        _failureCode = failure.code;
      });
    }
  }

  Future<void> _show(DecodedPhoto photo) async {
    final ui.Image image;
    try {
      image = await _imageOf(photo);
    } on Object catch (e, stack) {
      _fail(e, stack);
      return;
    }
    if (!mounted) {
      image.dispose();
      return;
    }
    final old = _image;
    setState(() {
      _photo = photo;
      _image = image;
    });
    old?.dispose();
  }

  Future<DecodedPhoto?> _run(PhotoEditJob job) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      return await compute(applyPhotoEdits, job);
    } catch (e, stack) {
      _fail(e, stack);
      return null;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _rotate() => setState(() => _turns = (_turns + 1) % 4);

  Future<void> _bakeTurns() async {
    if (_turns == 0) return;
    final result = await _run(PhotoEditJob(photo: _photo, turns: _turns));
    if (result == null || !mounted) return;
    await _show(result);
    if (mounted) setState(() => _turns = 0);
  }

  Future<void> _toggleCrop() async {
    if (!_cropping) {
      await _bakeTurns();
      if (!mounted || _failed) return;
      setState(() {
        _crop = const Rect.fromLTRB(0.1, 0.1, 0.9, 0.9);
        _cropping = true;
        _showBrightness = false;
      });
      return;
    }
    final result = await _run(
      PhotoEditJob(
        photo: _photo,
        crop: [_crop.left, _crop.top, _crop.right, _crop.bottom],
      ),
    );
    if (result == null || !mounted) return;
    await _show(result);
    if (mounted) setState(() => _cropping = false);
  }

  Future<void> _done() async {
    if (_turns == 0 && _brightness == 0) {
      context.pop(_photo);
      return;
    }
    final result = await _run(
      PhotoEditJob(photo: _photo, turns: _turns, brightness: _brightness),
    );
    if (result != null && mounted) context.pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final image = _image;
    final idle = !_busy && image != null;
    final canDone = idle && !_cropping;
    const onDark = Color(0xFFFFFFFF);
    return Scaffold(
      backgroundColor: const Color(0xFF000000),
      body: QaId(
        CaptureKeys.editorScreen,
        child: Column(
          children: [
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: SafeArea(
                bottom: false,
                child: SizedBox(
                  height: sb.sizing.appBar,
                  child: Row(
                    children: [
                      const SizedBox(width: 4),
                      QaId(
                        CaptureKeys.editorCancel,
                        child: SbPressable(
                          onTap: () => context.pop(),
                          radius: 24,
                          semanticLabel: t.photoEditor.cancel,
                          excludeChildSemantics: true,
                          child: SizedBox(
                            width: sb.target,
                            height: sb.target,
                            child: const Icon(
                              Icons.close_rounded,
                              color: onDark,
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            t.photoEditor.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: sb.text.title.copyWith(color: onDark),
                          ),
                        ),
                      ),
                      QaId(
                        CaptureKeys.editorDone,
                        child: SbPressable(
                          onTap: canDone ? _done : null,
                          semanticLabel: t.photoEditor.done,
                          excludeChildSemantics: true,
                          child: Container(
                            constraints: BoxConstraints(minHeight: sb.target),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            alignment: Alignment.center,
                            child: Text(
                              t.photoEditor.done,
                              style: sb.text.label.copyWith(
                                color: canDone
                                    ? c.accent
                                    : const Color(0x99FFFFFF),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: image == null
                        ? const SizedBox.shrink()
                        : _Canvas(
                            image: image,
                            turns: _turns,
                            brightness: _brightness,
                            cropping: _cropping,
                            crop: _crop,
                            onCrop: (r) => setState(() => _crop = r),
                            label: t.photoEditor.preview,
                          ),
                  ),
                  if (_busy || image == null)
                    Positioned.fill(
                      child: ColoredBox(
                        color: const Color(0x66000000),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const CircularProgressIndicator(color: onDark),
                              const SizedBox(height: 12),
                              Text(
                                t.photoEditor.processing,
                                style: sb.text.body.copyWith(color: onDark),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_failed)
              Padding(
                padding: EdgeInsets.fromLTRB(sb.margin, 8, sb.margin, 0),
                child: Text(
                  '${t.photoEditor.error}\n${t.imageIntake.code(code: _failureCode ?? 'edit-Error')}',
                  style: sb.text.bodySmall.copyWith(
                    color: const Color(0xFFFFB4AB),
                  ),
                ),
              ),
            if (_showBrightness && !_cropping)
              MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: QaId(
                  CaptureKeys.editorBrightnessSlider,
                  child: _BrightnessPanel(
                    value: _brightness,
                    enabled: idle,
                    onChanged: (v) => setState(() => _brightness = v),
                  ),
                ),
              ),
            if (_cropping)
              Padding(
                padding: EdgeInsets.fromLTRB(sb.margin, 12, sb.margin, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        t.photoEditor.crop_hint,
                        style: sb.text.bodySmall.copyWith(color: onDark),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SbButton(
                      label: t.photoEditor.crop_cancel,
                      kind: SbButtonKind.tonal,
                      qaKey: CaptureKeys.editorCropCancel,
                      onPressed: _busy
                          ? null
                          : () => setState(() => _cropping = false),
                    ),
                  ],
                ),
              ),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: sb.margin,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _Tool(
                        qaKey: CaptureKeys.editorRotate,
                        icon: Icons.rotate_90_degrees_cw_outlined,
                        label: t.photoEditor.rotate,
                        semanticLabel: t.photoEditor.rotate_label,
                        onTap: idle && !_cropping ? _rotate : null,
                      ),
                    ),
                    Expanded(
                      child: _Tool(
                        qaKey: CaptureKeys.editorCrop,
                        icon: _cropping
                            ? Icons.check_rounded
                            : Icons.crop_rounded,
                        label: _cropping
                            ? t.photoEditor.crop_apply
                            : t.photoEditor.crop,
                        selected: _cropping,
                        onTap: idle ? _toggleCrop : null,
                      ),
                    ),
                    Expanded(
                      child: _Tool(
                        qaKey: CaptureKeys.editorBrightnessTool,
                        icon: Icons.brightness_6_outlined,
                        label: t.photoEditor.brightness,
                        selected: _showBrightness,
                        onTap: idle && !_cropping
                            ? () => setState(
                                () => _showBrightness = !_showBrightness,
                              )
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SbStickyActionBar(
              primary: SbButton(
                label: t.photoEditor.done,
                expanded: true,
                qaKey: CaptureKeys.editorDoneBar,
                onPressed: canDone ? _done : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Tool extends StatelessWidget {
  const _Tool({
    required this.qaKey,
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.semanticLabel,
  });

  final String qaKey;
  final IconData icon;
  final String label;
  final String? semanticLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final enabled = onTap != null;
    final color = !enabled
        ? const Color(0x66FFFFFF)
        : selected
        ? sb.colors.accent
        : const Color(0xFFFFFFFF);
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: onTap,
        selected: selected,
        semanticLabel: semanticLabel ?? label,
        excludeChildSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 32, color: color),
                const SizedBox(height: 2),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: sb.text.labelSmall.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BrightnessPanel extends StatelessWidget {
  const _BrightnessPanel({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final label = t.photoEditor.brightness_value(
      value: value.round().toString(),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(sb.margin, 8, sb.margin, 0),
      child: Row(
        children: [
          const Icon(Icons.brightness_low_rounded, color: Color(0xFFFFFFFF)),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: sb.colors.accent,
                thumbColor: sb.colors.accent,
                inactiveTrackColor: const Color(0x44FFFFFF),
              ),
              child: QaId(
                CaptureKeys.editorBrightness,
                child: Slider(
                  value: value,
                  min: -brightnessRange,
                  max: brightnessRange,
                  divisions: 20,
                  label: label,
                  semanticFormatterCallback: (v) => t.photoEditor
                      .brightness_value(value: v.round().toString()),
                  onChanged: enabled ? onChanged : null,
                ),
              ),
            ),
          ),
          const Icon(Icons.brightness_high_rounded, color: Color(0xFFFFFFFF)),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 56),
            child: Text(
              label,
              textAlign: TextAlign.end,
              softWrap: false,
              style: sb.text.mono.copyWith(color: const Color(0xFFFFFFFF)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Canvas extends StatelessWidget {
  const _Canvas({
    required this.image,
    required this.turns,
    required this.brightness,
    required this.cropping,
    required this.crop,
    required this.onCrop,
    required this.label,
  });

  final ui.Image image;
  final int turns;
  final double brightness;
  final bool cropping;
  final Rect crop;
  final ValueChanged<Rect> onCrop;
  final String label;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final swap = turns.isOdd;
        final iw = (swap ? image.height : image.width).toDouble();
        final ih = (swap ? image.width : image.height).toDouble();
        final fit = math.min(box.maxWidth / iw, box.maxHeight / ih);
        final size = Size(iw * fit, ih * fit);
        final shown = SizedBox(
          width: size.width,
          height: size.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: QaId(
                  CaptureKeys.editorPreview,
                  child: Semantics(
                    label: label,
                    image: true,
                    child: ColorFiltered(
                      colorFilter: brightnessFilter(brightness),
                      child: RotatedBox(
                        quarterTurns: turns,
                        child: RawImage(image: image, fit: BoxFit.fill),
                      ),
                    ),
                  ),
                ),
              ),
              if (cropping)
                Positioned.fill(
                  child: _CropOverlay(crop: crop, onChanged: onCrop),
                ),
            ],
          ),
        );
        return Center(child: shown);
      },
    );
  }
}

class _CropOverlay extends StatelessWidget {
  const _CropOverlay({required this.crop, required this.onChanged});

  final Rect crop;
  final ValueChanged<Rect> onChanged;

  Rect _clamp(Rect r) {
    var l = r.left.clamp(0.0, 1 - _minCropFraction);
    var t = r.top.clamp(0.0, 1 - _minCropFraction);
    var rr = r.right.clamp(l + _minCropFraction, 1.0);
    var b = r.bottom.clamp(t + _minCropFraction, 1.0);
    l = math.min(l, rr - _minCropFraction);
    t = math.min(t, b - _minCropFraction);
    rr = math.max(rr, l + _minCropFraction);
    b = math.max(b, t + _minCropFraction);
    return Rect.fromLTRB(l, t, rr, b);
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.sb.colors.accent;
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        final h = box.maxHeight;
        final rect = Rect.fromLTRB(
          crop.left * w,
          crop.top * h,
          crop.right * w,
          crop.bottom * h,
        );
        Widget handle(Alignment a) {
          final center = Offset(
            rect.left + (a.x + 1) / 2 * rect.width,
            rect.top + (a.y + 1) / 2 * rect.height,
          );
          return Positioned(
            left: center.dx - 24,
            top: center.dy - 24,
            width: 48,
            height: 48,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (d) {
                final m = Offset(d.delta.dx / w, d.delta.dy / h);
                onChanged(
                  _clamp(
                    Rect.fromLTRB(
                      crop.left + (m.dx != 0 && a.x < 0 ? m.dx : 0),
                      crop.top + (m.dy != 0 && a.y < 0 ? m.dy : 0),
                      crop.right + (m.dx != 0 && a.x > 0 ? m.dx : 0),
                      crop.bottom + (m.dy != 0 && a.y > 0 ? m.dy : 0),
                    ),
                  ),
                );
              },
              child: Center(
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: accent,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFFFFFFF),
                      width: 2,
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _CropPainter(rect: rect, color: accent),
              ),
            ),
            Positioned.fromRect(
              rect: rect,
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanUpdate: (d) {
                  final dx = (d.delta.dx / w).clamp(-crop.left, 1 - crop.right);
                  final dy = (d.delta.dy / h).clamp(-crop.top, 1 - crop.bottom);
                  onChanged(crop.shift(Offset(dx, dy)));
                },
              ),
            ),
            handle(Alignment.topLeft),
            handle(Alignment.topRight),
            handle(Alignment.bottomLeft),
            handle(Alignment.bottomRight),
          ],
        );
      },
    );
  }
}

class _CropPainter extends CustomPainter {
  const _CropPainter({required this.rect, required this.color});

  final Rect rect;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final dim = Paint()..color = const Color(0x99000000);
    final outer = Path()..addRect(Offset.zero & size);
    final inner = Path()..addRect(rect);
    canvas.drawPath(Path.combine(PathOperation.difference, outer, inner), dim);
    canvas.drawRect(
      rect,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    final grid = Paint()
      ..color = const Color(0x66FFFFFF)
      ..strokeWidth = 1;
    for (var i = 1; i < 3; i++) {
      final x = rect.left + rect.width * i / 3;
      final y = rect.top + rect.height * i / 3;
      canvas.drawLine(Offset(x, rect.top), Offset(x, rect.bottom), grid);
      canvas.drawLine(Offset(rect.left, y), Offset(rect.right, y), grid);
    }
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.rect != rect || old.color != color;
}
