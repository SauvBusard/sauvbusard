import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';

class MapClusterBubble extends StatelessWidget {
  const MapClusterBubble({
    super.key,
    required this.count,
    required this.distribution,
    this.nests = 0,
    this.semanticLabel,
  });

  final int count;
  final Map<String, int> distribution;
  final int nests;
  final String? semanticLabel;

  static double sizeFor(int count) => switch (count) {
    < 10 => 36,
    < 100 => 40,
    < 1000 => 44,
    _ => 48,
  };

  static String abbreviate(int count) {
    if (count < 1000) return '$count';
    final k = count / 1000;
    return k < 10
        ? '${k.toStringAsFixed(1).replaceAll('.0', '')}k'
        : '${k.round()}k';
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final size = sizeFor(count);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final bubble = Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _ClusterRingPainter(
                    distribution: distribution,
                    halo: c.surface,
                    edge: sb.isSun ? c.lineStrong : c.line,
                    shadow: sb.isSun || sb.isDark
                        ? null
                        : Colors.black.withValues(alpha: 0.5),
                  ),
                  child: Center(
                    child: Text(
                      abbreviate(count),
                      maxLines: 1,
                      textScaler: TextScaler.noScaling,
                      style: sb.text.label.copyWith(
                        color: c.ink,
                        fontWeight: FontWeight.w800,
                        fontSize: count < 100 ? 14 : 13,
                        height: 1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (nests > 0)
              Positioned(
                right: -4,
                top: -4,
                child: Container(
                  width: 17,
                  height: 17,
                  decoration: BoxDecoration(
                    color: c.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: c.ink, width: 1.2),
                  ),
                  alignment: Alignment.center,
                  child: SbNestCup(color: c.ink, size: 12),
                ),
              ),
          ],
        ),
      ),
    );
    if (reduce) return bubble;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.6, end: 1),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: bubble,
    );
  }
}

class _ClusterRingPainter extends CustomPainter {
  const _ClusterRingPainter({
    required this.distribution,
    required this.halo,
    required this.edge,
    required this.shadow,
  });

  final Map<String, int> distribution;
  final Color halo;
  final Color edge;
  final Color? shadow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 1;
    if (shadow != null) {
      canvas.drawCircle(
        center.translate(0, 1.5),
        radius,
        Paint()
          ..color = shadow!
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
    }
    canvas.drawCircle(center, radius, Paint()..color = halo);
    canvas.drawCircle(
      center,
      radius - 0.5,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final total = distribution.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return;
    const ring = 3.5;
    final rect = Rect.fromCircle(center: center, radius: radius - 2 - ring / 2);
    final present = [
      for (final code in SbSpecies.all.keys)
        if ((distribution[code] ?? 0) > 0) code,
    ];
    final gap = present.length > 1 ? 0.14 : 0.0;
    var start = -math.pi / 2;
    for (final code in present) {
      final sweep = 2 * math.pi * distribution[code]! / total;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0.02),
        false,
        Paint()
          ..color = SbSpecies.all[code]!.fill
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring
          ..strokeCap = present.length > 1 ? StrokeCap.round : StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_ClusterRingPainter old) =>
      old.halo != halo ||
      old.edge != edge ||
      old.shadow != shadow ||
      !_same(old.distribution, distribution);

  bool _same(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }
}
