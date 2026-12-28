import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import 'sb_base.dart';
import 'sb_icon_data.dart';
import 'sb_icon_set.dart';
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

const _badgeWhite = Color(0xFFFFFFFF);

class _SpeciesLetter extends StatelessWidget {
  const _SpeciesLetter({required this.species, required this.onColor});

  final String? species;
  final bool onColor;

  @override
  Widget build(BuildContext context) {
    final token = SbSpecies.of(species);
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: onColor ? _badgeWhite : token.fill,
        shape: BoxShape.circle,
        border: Border.all(
          color: onColor ? context.sb.colors.ink : _badgeWhite,
          width: 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: _fixedText(
        Text(
          token.letter,
          maxLines: 1,
          style: TextStyle(
            fontFamily: sbFontFamily,
            fontSize: 12,
            height: 1,
            fontWeight: FontWeight.w800,
            color: onColor ? token.fill : _badgeWhite,
          ),
        ),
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
    final sb = context.sb;
    final token = SbSpecies.of(species);
    final box = sb.isSun && size == 36 ? 44.0 : size;
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: RepaintBoundary(
        child: SizedBox(
          width: box,
          height: box,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: token.fill,
                    shape: BoxShape.circle,
                    border: Border.all(color: _badgeWhite, width: 2),
                    boxShadow: [
                      BoxShadow(color: sb.colors.ink, spreadRadius: 1),
                    ],
                  ),
                  child: Center(
                    child: SbIcon(
                      sbSpeciesIcon(species),
                      size: box * 0.8,
                      color: _badgeWhite,
                    ),
                  ),
                ),
              ),
              if (unsynced)
                Positioned.fill(
                  child: SbDashedBox(
                    color: sb.colors.ink,
                    width: 2,
                    radius: box / 2,
                    dash: 3,
                    gap: 3,
                  ),
                ),
              if (box >= 32)
                Positioned(
                  right: -5,
                  bottom: -5,
                  child: _SpeciesLetter(species: species, onColor: true),
                ),
              if (own)
                const Positioned(
                  top: -4,
                  left: -4,
                  child: SbOwnMark(),
                ),
            ],
          ),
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
    final radius = s * 0.24;
    final glyph = SbIcon(SbIcons.nestChick, size: s * 0.74, color: token.glyph);
    final Widget body = token.dashed
        ? SizedBox(
            width: s,
            height: s,
            child: SbDashedBox(
              color: token.border!,
              width: 2,
              radius: radius,
              fill: token.fill,
              child: Center(child: glyph),
            ),
          )
        : Container(
            width: s,
            height: s,
            decoration: BoxDecoration(
              color: token.fill,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: token.border ?? _badgeWhite,
                width: token.border == null ? 1.5 : 1,
              ),
              boxShadow: [BoxShadow(color: sb.colors.ink, spreadRadius: 1)],
            ),
            alignment: Alignment.center,
            child: glyph,
          );
    final offset = -5 - (base - s) / 2;
    return Semantics(
      label: semanticLabel,
      image: true,
      excludeSemantics: semanticLabel != null,
      child: RepaintBoundary(
        child: SizedBox(
          width: base,
          height: base,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              body,
              if (base >= 32)
                Positioned(
                  left: offset,
                  top: offset,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: token.fill,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: token.border ?? _badgeWhite,
                        width: 1.5,
                      ),
                      boxShadow: [BoxShadow(color: sb.colors.ink)],
                    ),
                    alignment: Alignment.center,
                    child: SbIcon(
                      sbStatusIcon(status),
                      size: 13,
                      color: token.glyph,
                    ),
                  ),
                ),
              if (species != null && base >= 32)
                Positioned(
                  right: offset,
                  bottom: offset,
                  child: _SpeciesLetter(species: species, onColor: false),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NestGlyphPainter extends CustomPainter {
  const _NestGlyphPainter({required this.cup, required this.egg, required this.eggBorder});

  final Color cup;
  final Color egg;
  final Color eggBorder;

  static final _cupPath = Path()
    ..moveTo(1.5, 15.5)
    ..lineTo(28.5, 15.5)
    ..cubicTo(28.5, 23, 23, 27.5, 15, 27.5)
    ..cubicTo(7, 27.5, 1.5, 23, 1.5, 15.5)
    ..close();

  static final _eggPath = Path()
    ..moveTo(15, 1.5)
    ..cubicTo(19.6, 1.5, 22.2, 8, 22.2, 12.5)
    ..cubicTo(22.2, 16.6, 19, 19.5, 15, 19.5)
    ..cubicTo(11, 19.5, 7.8, 16.6, 7.8, 12.5)
    ..cubicTo(7.8, 8, 10.4, 1.5, 15, 1.5)
    ..close();

  static final _twigs = Path()
    ..moveTo(3.4, 16.6)
    ..lineTo(0.6, 12.4)
    ..moveTo(5.6, 16.4)
    ..lineTo(4.6, 11.8)
    ..moveTo(26.6, 16.6)
    ..lineTo(29.4, 12.4)
    ..moveTo(24.4, 16.4)
    ..lineTo(25.4, 11.8);

  static final _weave = Path()
    ..moveTo(4.5, 19.3)
    ..cubicTo(11, 21.6, 19, 21.6, 25.5, 19.3)
    ..moveTo(7.5, 23.2)
    ..cubicTo(12, 24.8, 18, 24.8, 22.5, 23.2);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 30, size.height / 30);
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final shadow = Colors.black.withValues(alpha: 0.4);
    canvas.save();
    canvas.translate(0, 1.5);
    canvas.drawPath(_cupPath, stroke(shadow, 3.2));
    canvas.restore();
    for (final p in [_eggPath, _cupPath]) {
      canvas.drawPath(p, stroke(_badgeWhite, 3.2));
    }
    canvas.drawPath(_twigs, stroke(_badgeWhite, 4.6));
    canvas.drawPath(_eggPath, Paint()..color = egg);
    canvas.drawPath(_eggPath, stroke(eggBorder, 1.2));
    canvas.drawPath(_twigs, stroke(cup, 1.8));
    canvas.drawPath(_cupPath, Paint()..color = cup);
    canvas.drawPath(_weave, stroke(_badgeWhite.withValues(alpha: 0.7), 1.1));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_NestGlyphPainter old) =>
      old.cup != cup || old.egg != egg || old.eggBorder != eggBorder;
}

class SbNestCup extends StatelessWidget {
  const SbNestCup({super.key, required this.color, this.size = 12});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _NestGlyphPainter(cup: color, egg: _badgeWhite, eggBorder: color),
  );
}

class _OwnMarkPainter extends CustomPainter {
  const _OwnMarkPainter({required this.fill, required this.edge, required this.halo});

  final Color fill;
  final Color edge;
  final Color halo;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2 - 1;
    final inner = outer * 0.45;
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? outer : inner;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = c + Offset(math.cos(a), math.sin(a)) * r;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..color = halo
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_OwnMarkPainter old) =>
      old.fill != fill || old.edge != edge || old.halo != halo;
}

class SbOwnMark extends StatelessWidget {
  const SbOwnMark({super.key, this.size = 16});

  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    return CustomPaint(
      size: Size.square(size),
      painter: _OwnMarkPainter(fill: c.accent, edge: c.ink, halo: _badgeWhite),
    );
  }
}

class SbMapGlyph extends StatelessWidget {
  const SbMapGlyph({
    super.key,
    required this.species,
    this.nestStatus,
    this.size = 36,
    this.own = false,
    this.unsynced = false,
  });

  final String? species;
  final String? nestStatus;
  final double size;
  final bool own;
  final bool unsynced;

  static const _outline = [
    Offset(-1.6, 0),
    Offset(1.6, 0),
    Offset(0, -1.6),
    Offset(0, 1.6),
    Offset(-1.2, -1.2),
    Offset(1.2, -1.2),
    Offset(-1.2, 1.2),
    Offset(1.2, 1.2),
  ];

  List<Widget> _bird(SbIconData icon, Color fill) => [
    Transform.translate(
      offset: const Offset(0, 1.5),
      child: SbIcon(icon, size: size, color: Colors.black.withValues(alpha: 0.4)),
    ),
    for (final o in _outline)
      Transform.translate(
        offset: o,
        child: SbIcon(icon, size: size, color: _badgeWhite),
      ),
    SbIcon(icon, size: size, color: fill),
  ];

  List<Widget> _nest(SbNestStatusToken status, Color fill) {
    final u = size / 30;
    return [
      Positioned.fill(
        child: CustomPaint(
          painter: _NestGlyphPainter(
            cup: fill,
            egg: status.fill,
            eggBorder: status.border ?? status.fill,
          ),
        ),
      ),
      Positioned(
        left: 9.15 * u,
        top: 4.65 * u,
        child: SbIcon(sbStatusIcon(status.code), size: 11.7 * u, color: status.glyph),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final token = SbSpecies.of(species);
    final status = nestStatus == null ? null : SbNestStatus.of(nestStatus);
    final k = size / 36;
    return RepaintBoundary(
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (status == null)
              ..._bird(sbSpeciesIcon(species), token.fill)
            else
              ..._nest(status, token.fill),
            if (unsynced)
              Positioned.fill(
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned(
                      left: -1 * k,
                      top: -1 * k,
                      right: -1 * k,
                      bottom: -1 * k,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: _badgeWhite, width: 4.5 * k),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: SbDashedBox(
                        color: sb.colors.ink,
                        width: 2.5 * k,
                        radius: size / 2,
                        dash: 3,
                        gap: 3,
                      ),
                    ),
                  ],
                ),
              ),
            Positioned(
              right: -4 * k,
              bottom: -4 * k,
              child: Container(
                width: 18 * k,
                height: 18 * k,
                decoration: BoxDecoration(
                  color: token.fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: _badgeWhite, width: 1.5 * k),
                ),
                alignment: Alignment.center,
                child: _fixedText(
                  Text(
                    token.letter,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: sbFontFamily,
                      fontSize: 12 * k,
                      height: 1,
                      fontWeight: FontWeight.w800,
                      color: _badgeWhite,
                    ),
                  ),
                ),
              ),
            ),
            if (own)
              Positioned(
                top: -5 * k,
                left: -5 * k,
                child: SbOwnMark(size: 16 * k),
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
