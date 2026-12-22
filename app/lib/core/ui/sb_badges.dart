import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import 'sb_base.dart';
import 'sb_icon_data.dart';
import 'sb_theme.dart';
import 'tokens.dart';

Widget _fixedText(Widget child) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
    child: child,
  ),
);

class _DashedRingPainter extends CustomPainter {
  const _DashedRingPainter({
    required this.color,
    required this.width,
    this.radius,
    this.dash = 4,
    this.gap = 3,
  });

  final Color color;
  final double width;
  final double? radius;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    final rect = Offset.zero & size;
    final path = radius == null
        ? (Path()..addOval(rect.deflate(width / 2)))
        : (Path()
            ..addRRect(RRect.fromRectAndRadius(rect.deflate(width / 2), Radius.circular(radius!))));
    for (final PathMetric m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, math.min(d + dash, m.length)), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRingPainter old) =>
      old.color != color || old.width != width || old.radius != radius;
}

class SbDashedBox extends StatelessWidget {
  const SbDashedBox({
    super.key,
    required this.color,
    this.width = 1.5,
    this.radius = 0,
    this.fill,
    this.child,
    this.dash = 4,
    this.gap = 3,
  });

  final Color color;
  final double width;
  final double radius;
  final Color? fill;
  final Widget? child;
  final double dash;
  final double gap;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      foregroundPainter: _DashedRingPainter(
        color: color,
        width: width,
        radius: radius,
        dash: dash,
        gap: gap,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(radius)),
        child: child,
      ),
    );
  }
}

class SbSpeciesBadge extends StatelessWidget {
  const SbSpeciesBadge({
    super.key,
    required this.species,
    this.size = 36,
    this.own = false,
    this.unsynced = false,
    this.semanticLabel,
  });

  final String? species;
  final double size;
  final bool own;
  final bool unsynced;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final token = SbSpecies.of(species);
    final sb = context.sb;
    final large = size >= 36;
    final text = large ? token.abbr : token.letter;
    final bigSize = sb.isSun && size == 36 ? 44.0 : size;
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: SizedBox(
        width: bigSize,
        height: bigSize,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: token.fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFFFFFFF), width: 2),
                  boxShadow: [BoxShadow(color: sb.colors.ink, spreadRadius: 1, blurRadius: 0)],
                ),
                alignment: Alignment.center,
                child: _fixedText(
                  Text(
                    text,
                    maxLines: 1,
                    style: sb.text.labelSmall.copyWith(
                      color: const Color(0xFFFFFFFF),
                      fontWeight: FontWeight.w700,
                      fontSize: large ? (bigSize >= 40 ? 14 : 13) : 13,
                      height: 1,
                    ),
                  ),
                ),
              ),
            ),
            if (unsynced)
              Positioned.fill(
                child: CustomPaint(
                  painter: _DashedRingPainter(color: sb.colors.ink, width: 2, dash: 3, gap: 3),
                ),
              ),
            if (own)
              Positioned(
                top: -2,
                right: -2,
                child: Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: sb.colors.accent,
                    shape: BoxShape.circle,
                    border: Border.all(color: sb.colors.ink, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SbNestBadge extends StatelessWidget {
  const SbNestBadge({
    super.key,
    required this.status,
    this.species,
    this.size = 36,
    this.reduceFinal = true,
    this.semanticLabel,
  });

  final String status;
  final String? species;
  final double size;
  final bool reduceFinal;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final token = SbNestStatus.of(status);
    final isFinal = status == 'fledged_cleared' || status == 'failed';
    final base = sb.isSun && size == 36 ? 44.0 : size;
    final s = reduceFinal && isFinal ? base * 0.8 : base;
    final radius = s * 0.22;
    final hasSpecies = species != null && size >= 36;
    Widget body = Container(
      width: s,
      height: s,
      decoration: BoxDecoration(
        color: token.fill,
        borderRadius: BorderRadius.circular(radius),
        border: token.border != null && !token.dashed
            ? Border.all(color: token.border!, width: 1)
            : null,
      ),
      alignment: Alignment.center,
      child: SbIcon(sbStatusIcon(status), size: s * 0.6, color: token.glyph),
    );
    if (token.dashed) {
      body = SizedBox(
        width: s,
        height: s,
        child: SbDashedBox(
          color: token.border!,
          width: 2,
          radius: radius,
          fill: token.fill,
          child: Center(
            child: SbIcon(sbStatusIcon(status), size: s * 0.6, color: token.glyph),
          ),
        ),
      );
    }
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: SizedBox(
        width: base,
        height: base,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            body,
            if (hasSpecies)
              Positioned(
                right: -4 - (base - s) / 2,
                bottom: -4 - (base - s) / 2,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: SbSpecies.of(species).fill,
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFFFFFFFF), width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: _fixedText(
                    Text(
                      SbSpecies.of(species).letter,
                      style: const TextStyle(
                        fontFamily: sbFontFamily,
                        fontSize: 13,
                        height: 1,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFFFFFFF),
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

class _ClusterPainter extends CustomPainter {
  const _ClusterPainter({required this.distribution, required this.ring, required this.ink});

  final Map<String, int> distribution;
  final double ring;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final total = distribution.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return;
    final rect = (Offset.zero & size).deflate(ring / 2);
    var start = -math.pi / 2;
    for (final code in SbSpecies.all.keys) {
      final n = distribution[code] ?? 0;
      if (n == 0) continue;
      final sweep = 2 * math.pi * n / total;
      final gap = distribution.length > 1 ? 0.06 : 0.0;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(sweep - gap, 0.01),
        false,
        Paint()
          ..color = SbSpecies.all[code]!.fill
          ..style = PaintingStyle.stroke
          ..strokeWidth = ring
          ..strokeCap = StrokeCap.butt,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_ClusterPainter old) =>
      old.ring != ring || old.ink != ink || !_sameMap(old.distribution, distribution);

  bool _sameMap(Map<String, int> a, Map<String, int> b) {
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      if (b[e.key] != e.value) return false;
    }
    return true;
  }
}

class SbClusterBubble extends StatelessWidget {
  const SbClusterBubble({
    super.key,
    required this.count,
    required this.distribution,
    this.semanticLabel,
  });

  final int count;
  final Map<String, int> distribution;
  final String? semanticLabel;

  static double sizeFor(int count) => count < 10 ? 36 : (count < 100 ? 44 : 52);

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final size = sizeFor(count);
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: SizedBox(
        width: size,
        height: size,
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _ClusterPainter(distribution: distribution, ring: 4, ink: sb.colors.ink),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Container(
                decoration: BoxDecoration(
                  color: sb.colors.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: sb.colors.ink, width: 2),
                ),
                alignment: Alignment.center,
                child: _fixedText(
                  Text(
                    '$count',
                    maxLines: 1,
                    style: sb.text.label.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      height: 1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class SbBlurCell extends StatelessWidget {
  const SbBlurCell({
    super.key,
    this.size = 72,
    this.count,
    this.hatched = false,
    this.pill = false,
    this.semanticLabel,
  });

  final double size;
  final int? count;
  final bool hatched;
  final bool pill;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    if (pill) {
      return Semantics(
        label: semanticLabel,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: c.infoContainer,
            shape: BoxShape.circle,
            border: Border.all(color: c.info, width: 1.5),
          ),
          alignment: Alignment.center,
          child: _fixedText(
            Text(
              '${count ?? ''}',
              style: sb.text.labelSmall.copyWith(
                color: c.onInfoContainer,
                fontWeight: FontWeight.w700,
                height: 1,
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: SizedBox(
        width: size,
        height: size,
        child: SbDashedBox(
          color: c.info,
          width: 1.5,
          fill: sb.isSun ? null : c.info.withValues(alpha: 0.08),
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (hatched)
                Positioned.fill(
                  child: CustomPaint(painter: _HatchPainter(color: c.info.withValues(alpha: 0.2))),
                ),
              if (count != null)
                Container(
                  constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(13),
                    border: Border.all(color: c.info, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: _fixedText(
                    Text(
                      '$count',
                      style: sb.text.labelSmall.copyWith(
                        color: c.info,
                        fontWeight: FontWeight.w700,
                        height: 1,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HatchPainter extends CustomPainter {
  const _HatchPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    const spacing = 8.0;
    final slope = math.tan(20 * math.pi / 180);
    for (
      var x = -size.height / slope;
      x < size.width + size.height;
      x += spacing / math.sin(70 * math.pi / 180) * 1
    ) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height / slope, 0), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HatchPainter old) => old.color != color;
}

class SbFurrows extends StatelessWidget {
  const SbFurrows({super.key, this.height = 120, this.color});

  final double height;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    if (sb.isSun) return SizedBox(height: height);
    final tint =
        color ??
        (sb.isDark
            ? sb.colors.primary.withValues(alpha: 0.12)
            : sb.colors.accent.withValues(alpha: 0.35));
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: _HatchPainter(color: tint)),
      ),
    );
  }
}

enum SbLifecycleState { reached, current, upcoming, skipped }

const sbLifecycleSteps = [
  'suspected',
  'located',
  'marked',
  'protected',
  'fledged',
  'fledged_cleared',
];

class SbLifecycle extends StatelessWidget {
  const SbLifecycle({
    super.key,
    required this.status,
    required this.labels,
    required this.semanticLabel,
    this.dates = const {},
    this.reached = const {},
    this.failureLabel,
    this.failureDetail,
    this.mini = false,
  });

  final String status;
  final Map<String, String> labels;
  final Map<String, String> dates;
  final Set<String> reached;
  final String semanticLabel;
  final String? failureLabel;
  final String? failureDetail;
  final bool mini;

  bool get _failed => status == 'failed' || status == 'failed_protected';

  int get _currentIndex => _failed ? -1 : sbLifecycleSteps.indexOf(status);

  int get _lastReachedIndex {
    var last = -1;
    for (var i = 0; i < sbLifecycleSteps.length; i++) {
      if (reached.contains(sbLifecycleSteps[i])) last = i;
    }
    return last;
  }

  SbLifecycleState _stateOf(int i) {
    if (_failed) {
      return reached.contains(sbLifecycleSteps[i])
          ? SbLifecycleState.reached
          : SbLifecycleState.upcoming;
    }
    final cur = _currentIndex;
    if (i == cur) return SbLifecycleState.current;
    if (i < cur) {
      if (reached.isEmpty || reached.contains(sbLifecycleSteps[i])) return SbLifecycleState.reached;
      return SbLifecycleState.skipped;
    }
    return SbLifecycleState.upcoming;
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final scale = sbTextScale(context);
    final Widget body;
    if (mini) {
      body = _Mini(states: [for (var i = 0; i < 6; i++) _stateOf(i)], status: status);
    } else if (scale > 1.4) {
      body = _vertical(context, sb);
    } else {
      body = _horizontal(context, sb);
    }
    return Semantics(label: semanticLabel, excludeSemantics: true, child: body);
  }

  Widget _node(SbTheme sb, int i, SbLifecycleState state) {
    final code = sbLifecycleSteps[i];
    final token = SbNestStatus.of(code);
    final c = sb.colors;
    switch (state) {
      case SbLifecycleState.reached:
        return Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: token.fill,
            shape: BoxShape.circle,
            border: token.border == null ? null : Border.all(color: token.border!, width: 1),
          ),
          alignment: Alignment.center,
          child: SbIcon(sbStatusIcon(code), size: 12, color: token.glyph),
        );
      case SbLifecycleState.current:
        return Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: c.accent, width: 3),
            color: c.background,
          ),
          alignment: Alignment.center,
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: token.fill,
              shape: BoxShape.circle,
              border: token.border == null ? null : Border.all(color: token.border!, width: 1),
            ),
            alignment: Alignment.center,
            child: SbIcon(sbStatusIcon(code), size: 14, color: token.glyph),
          ),
        );
      case SbLifecycleState.skipped:
        return SizedBox(
          width: 20,
          height: 20,
          child: SbDashedBox(color: c.lineStrong, width: 2, radius: 10, dash: 3, gap: 2),
        );
      case SbLifecycleState.upcoming:
        return Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.background,
            border: Border.all(color: c.lineStrong, width: 2),
          ),
        );
    }
  }

  Widget _horizontal(BuildContext context, SbTheme sb) {
    final c = sb.colors;
    final states = [for (var i = 0; i < 6; i++) _stateOf(i)];
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final colW = width / 6;
        final lastReached = _failed ? _lastReachedIndex : _currentIndex;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 34,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _FlightLinePainter(
                        states: states,
                        solid: c.accent,
                        dotted: c.lineStrong,
                        colW: colW,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      for (var i = 0; i < 6; i++)
                        SizedBox(
                          width: colW,
                          child: Center(child: _node(sb, i, states[i])),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = 0; i < 6; i++)
                  SizedBox(
                    width: colW,
                    child: Column(
                      children: [
                        Text(
                          labels[sbLifecycleSteps[i]] ?? '',
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: sb.text.caption.copyWith(
                            color: states[i] == SbLifecycleState.current ? c.ink : c.inkMuted,
                            fontWeight: states[i] == SbLifecycleState.current
                                ? FontWeight.w700
                                : FontWeight.w400,
                          ),
                        ),
                        if (states[i] == SbLifecycleState.reached ||
                            states[i] == SbLifecycleState.current)
                          if (dates[sbLifecycleSteps[i]] != null)
                            Text(
                              dates[sbLifecycleSteps[i]]!,
                              textAlign: TextAlign.center,
                              style: sb.text.caption.copyWith(
                                color: c.inkMuted,
                                fontFeatures: const [FontFeature.tabularFigures()],
                              ),
                            ),
                      ],
                    ),
                  ),
              ],
            ),
            if (_failed && failureLabel != null) _failureBranch(sb, width, colW, lastReached),
          ],
        );
      },
    );
  }

  Widget _failureBranch(SbTheme sb, double width, double colW, int lastReached) {
    final c = sb.colors;
    final token = SbNestStatus.of(status);
    final center = (lastReached < 0 ? 0 : lastReached) * colW + colW / 2;
    const boxW = 180.0;
    final left = (center - boxW / 2).clamp(0.0, math.max(0.0, width - boxW)).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(left: center - 1),
          child: Container(width: 2, height: 14, color: c.danger),
        ),
        Padding(
          padding: EdgeInsets.only(left: left),
          child: SizedBox(
            width: boxW,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(color: token.fill, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: SbIcon(sbStatusIcon(status), size: 16, color: token.glyph),
                ),
                const SizedBox(height: 4),
                Text(
                  failureLabel!,
                  textAlign: TextAlign.center,
                  style: sb.text.labelSmall.copyWith(color: c.danger),
                ),
                if (failureDetail != null)
                  Text(
                    failureDetail!,
                    textAlign: TextAlign.center,
                    style: sb.text.caption.copyWith(color: c.inkMuted),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _vertical(BuildContext context, SbTheme sb) {
    final c = sb.colors;
    final states = [for (var i = 0; i < 6; i++) _stateOf(i)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < 6; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 36,
                  child: Column(
                    children: [
                      _node(sb, i, states[i]),
                      if (i < 5)
                        Expanded(
                          child: Container(
                            width: 2,
                            constraints: const BoxConstraints(minHeight: 12),
                            color: states[i + 1] == SbLifecycleState.upcoming ? c.line : c.accent,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 8, left: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          labels[sbLifecycleSteps[i]] ?? '',
                          style: sb.text.label.copyWith(
                            color: states[i] == SbLifecycleState.upcoming ? c.inkMuted : c.ink,
                          ),
                        ),
                        if (dates[sbLifecycleSteps[i]] != null &&
                            states[i] != SbLifecycleState.upcoming)
                          Text(
                            dates[sbLifecycleSteps[i]]!,
                            style: sb.text.caption.copyWith(color: c.inkMuted),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (_failed && failureLabel != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: SbNestStatus.of(status).fill,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: SbIcon(
                    sbStatusIcon(status),
                    size: 16,
                    color: SbNestStatus.of(status).glyph,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(failureLabel!, style: sb.text.label.copyWith(color: c.danger)),
                      if (failureDetail != null)
                        Text(failureDetail!, style: sb.text.caption.copyWith(color: c.inkMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _FlightLinePainter extends CustomPainter {
  const _FlightLinePainter({
    required this.states,
    required this.solid,
    required this.dotted,
    required this.colW,
  });

  final List<SbLifecycleState> states;
  final Color solid;
  final Color dotted;
  final double colW;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    for (var i = 0; i < 5; i++) {
      final x1 = colW * i + colW / 2 + 14;
      final x2 = colW * (i + 1) + colW / 2 - 14;
      final done = states[i + 1] != SbLifecycleState.upcoming;
      if (done) {
        final path = Path()
          ..moveTo(x1, y)
          ..quadraticBezierTo((x1 + x2) / 2, y - 3, x2, y);
        canvas.drawPath(
          path,
          Paint()
            ..color = solid
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round,
        );
      } else {
        var x = x1;
        final paint = Paint()
          ..color = dotted
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round;
        while (x < x2) {
          canvas.drawLine(Offset(x, y), Offset(math.min(x + 2, x2), y), paint);
          x += 6;
        }
      }
    }
  }

  @override
  bool shouldRepaint(_FlightLinePainter old) =>
      old.colW != colW ||
      old.solid != solid ||
      old.dotted != dotted ||
      old.states.join() != states.join();
}

class _Mini extends StatelessWidget {
  const _Mini({required this.states, required this.status});

  final List<SbLifecycleState> states;
  final String status;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final failed = status == 'failed' || status == 'failed_protected';
    final fill = failed ? c.danger : SbNestStatus.of(status).fill;
    final fillColor = status == 'located' ? c.accent : fill;
    Widget dot(SbLifecycleState s) {
      switch (s) {
        case SbLifecycleState.reached:
          return Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: fillColor, shape: BoxShape.circle),
          );
        case SbLifecycleState.current:
          return Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: fillColor,
              shape: BoxShape.circle,
              border: Border.all(color: c.accent, width: 3),
            ),
          );
        case SbLifecycleState.skipped:
          return SizedBox(
            width: 10,
            height: 10,
            child: SbDashedBox(color: c.lineStrong, width: 1.5, radius: 5, dash: 2, gap: 2),
          );
        case SbLifecycleState.upcoming:
          return Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: c.lineStrong, width: 1.5),
            ),
          );
      }
    }

    return SizedBox(
      height: 16,
      child: Row(
        children: [
          for (var i = 0; i < 6; i++) ...[
            dot(states[i]),
            if (i < 5)
              Expanded(
                child: Container(
                  height: 2,
                  color: states[i + 1] == SbLifecycleState.upcoming ? c.line : c.accent,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
