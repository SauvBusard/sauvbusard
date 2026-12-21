import 'package:material_ui/material_ui.dart';

final class SbIconPath {
  const SbIconPath(
    this.ops, {
    this.fill = true,
    this.strokeWidth = 0,
    this.cap = 0,
    this.join = 0,
    this.dash,
    this.opacity = 1,
    this.evenOdd = false,
  });

  final List<double> ops;
  final bool fill;
  final double strokeWidth;
  final int cap;
  final int join;
  final List<double>? dash;
  final double opacity;
  final bool evenOdd;

  Path buildPath() {
    final path = Path()..fillType = evenOdd ? PathFillType.evenOdd : PathFillType.nonZero;
    var i = 0;
    while (i < ops.length) {
      switch (ops[i++].toInt()) {
        case 0:
          path.moveTo(ops[i], ops[i + 1]);
          i += 2;
        case 1:
          path.lineTo(ops[i], ops[i + 1]);
          i += 2;
        case 2:
          path.cubicTo(ops[i], ops[i + 1], ops[i + 2], ops[i + 3], ops[i + 4], ops[i + 5]);
          i += 6;
        default:
          path.close();
      }
    }
    return path;
  }
}

final class SbIconData {
  const SbIconData(this.name, this.width, this.height, this.paths);

  final String name;
  final double width;
  final double height;
  final List<SbIconPath> paths;

  double get aspectRatio => width / height;

  static final _cache = <SbIconData, List<Path>>{};

  List<Path> get builtPaths => _cache.putIfAbsent(this, () {
    return [
      for (final p in paths) p.dash == null ? p.buildPath() : _dashed(p.buildPath(), p.dash!),
    ];
  });
}

Path _dashed(Path source, List<double> pattern) {
  final out = Path();
  for (final metric in source.computeMetrics()) {
    var distance = 0.0;
    var index = 0;
    var draw = true;
    while (distance < metric.length) {
      final len = pattern[index % pattern.length];
      if (draw) {
        out.addPath(metric.extractPath(distance, distance + len), Offset.zero);
      }
      distance += len;
      draw = !draw;
      index++;
    }
  }
  return out;
}

class SbIconPainter extends CustomPainter {
  const SbIconPainter(this.data, this.color);

  final SbIconData data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / data.width;
    canvas.save();
    canvas.scale(scale, size.height / data.height);
    final built = data.builtPaths;
    for (var i = 0; i < data.paths.length; i++) {
      final spec = data.paths[i];
      final paint = Paint()
        ..isAntiAlias = true
        ..color = spec.opacity == 1 ? color : color.withValues(alpha: color.a * spec.opacity);
      if (spec.fill) {
        paint.style = PaintingStyle.fill;
      } else {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = spec.strokeWidth
          ..strokeCap = StrokeCap.values[spec.cap]
          ..strokeJoin = StrokeJoin.values[spec.join];
      }
      canvas.drawPath(built[i], paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SbIconPainter old) => old.data != data || old.color != color;
}

class SbIcon extends StatelessWidget {
  const SbIcon(this.data, {super.key, this.size = 24, this.color, this.semanticLabel});

  final SbIconData data;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? IconTheme.of(context).color ?? const Color(0xFF000000);
    final icon = SizedBox(
      width: size,
      height: size / data.aspectRatio,
      child: CustomPaint(painter: SbIconPainter(data, resolved)),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(
      label: semanticLabel,
      image: true,
      child: ExcludeSemantics(child: icon),
    );
  }
}
