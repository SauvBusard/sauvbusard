import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

class PngFrame {
  const PngFrame({
    required this.title,
    required this.subtitle,
    required this.footer,
    required this.background,
    required this.ink,
    required this.muted,
    required this.fontFamily,
  });

  final String title;
  final String subtitle;
  final String footer;
  final Color background;
  final Color ink;
  final Color muted;
  final String fontFamily;
}

Future<Uint8List?> capturePng(
  GlobalKey key, {
  required PngFrame frame,
  double pixelRatio = 2,
}) async {
  final boundary =
      key.currentContext?.findRenderObject() as RenderRepaintBoundary?;
  if (boundary == null) return null;
  for (var i = 0; i < 5 && boundary.debugNeedsPaint; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  final chart = await boundary.toImage(pixelRatio: pixelRatio);
  final pad = 16 * pixelRatio;
  final width = chart.width + 2 * pad;

  TextPainter text(String value, double size, FontWeight weight, Color color) {
    return TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(
          fontFamily: frame.fontFamily,
          fontSize: size * pixelRatio,
          fontWeight: weight,
          color: color,
          height: 1.25,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: width - 2 * pad);
  }

  final title = text(frame.title, 20, FontWeight.w700, frame.ink);
  final subtitle = text(frame.subtitle, 14, FontWeight.w400, frame.muted);
  final footer = text(frame.footer, 13, FontWeight.w400, frame.muted);
  final gap = 8 * pixelRatio;
  final height = pad +
      title.height +
      4 * pixelRatio +
      subtitle.height +
      gap +
      chart.height +
      gap +
      footer.height +
      pad;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width, height),
    Paint()..color = frame.background,
  );
  var y = pad;
  title.paint(canvas, Offset(pad, y));
  y += title.height + 4 * pixelRatio;
  subtitle.paint(canvas, Offset(pad, y));
  y += subtitle.height + gap;
  canvas.drawImage(chart, Offset(pad, y), Paint());
  y += chart.height + gap;
  footer.paint(canvas, Offset(pad, y));
  chart.dispose();

  final picture = recorder.endRecording();
  final image = await picture.toImage(width.ceil(), height.ceil());
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data?.buffer.asUint8List();
}
