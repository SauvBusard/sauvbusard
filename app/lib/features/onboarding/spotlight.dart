import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';

@immutable
class SpotTarget {
  const SpotTarget({required this.rect, required this.radius, this.label});

  final Rect rect;
  final double radius;
  final String? label;

  RRect get rrect => RRect.fromRectAndRadius(rect, Radius.circular(radius));

  bool roughlyEquals(SpotTarget other) =>
      (rect.left - other.rect.left).abs() < 0.5 &&
      (rect.top - other.rect.top).abs() < 0.5 &&
      (rect.width - other.rect.width).abs() < 0.5 &&
      (rect.height - other.rect.height).abs() < 0.5 &&
      (radius - other.radius).abs() < 0.5;

  static SpotTarget lerp(SpotTarget a, SpotTarget b, double t) => SpotTarget(
    rect: Rect.lerp(a.rect, b.rect, t)!,
    radius: a.radius + (b.radius - a.radius) * t,
    label: b.label,
  );
}

bool _visible(Element element) {
  final box = element.renderObject;
  if (box is! RenderBox || !box.attached || !box.hasSize || box.size.isEmpty) {
    return false;
  }
  final route = ModalRoute.of(element);
  if (route == null) return true;
  final settled = (route.animation?.isCompleted ?? true) && (route.secondaryAnimation?.isDismissed ?? true);
  return route.isCurrent && settled;
}

List<Element> findTargets(Element root, List<String> keys) {
  final exact = <String>{};
  final prefixes = <String>[];
  for (final k in keys) {
    if (k.endsWith('*')) {
      prefixes.add(k.substring(0, k.length - 1));
    } else {
      exact.add(k);
    }
  }
  final exactHits = <Element>[];
  final prefixHits = <Element>[];
  void visit(Element element) {
    final key = element.widget.key;
    if (key is ValueKey<String>) {
      final value = key.value;
      if (exact.contains(value)) {
        exactHits.add(element);
      } else {
        for (final p in prefixes) {
          if (value.startsWith(p) && !value.substring(p.length).contains('.')) {
            prefixHits.add(element);
            break;
          }
        }
      }
    }
    element.visitChildElements(visit);
  }

  visit(root);
  final visibleExact = exactHits.where(_visible).toList();
  final visiblePrefix = prefixHits.where(_visible).toList();
  if (visiblePrefix.isEmpty) return visibleExact;
  Offset origin(Element e) => (e.renderObject! as RenderBox).localToGlobal(Offset.zero);
  visiblePrefix.sort((a, b) {
    final pa = origin(a);
    final pb = origin(b);
    final dy = pa.dy.compareTo(pb.dy);
    return dy != 0 ? dy : pa.dx.compareTo(pb.dx);
  });
  return [...visibleExact, visiblePrefix.first];
}

double? bottomChromeTop(Element root, RenderBox overlay) {
  double? top;
  void consider(Element element) {
    final box = element.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) return;
    final y = overlay.globalToLocal(box.localToGlobal(Offset.zero)).dy;
    top = top == null ? y : math.min(top!, y);
  }

  void inside(Element element) {
    if (element.widget is SbCaptureButton) consider(element);
    element.visitChildElements(inside);
  }

  void visit(Element element) {
    if (element.widget is SbNavBar) {
      if (_visible(element)) {
        consider(element);
        element.visitChildElements(inside);
      }
      return;
    }
    element.visitChildElements(visit);
  }

  visit(root);
  return top;
}

({double? radius, String? label}) _shapeOf(Element element, Size size) {
  double? radius;
  String? label;
  var depth = 0;
  void visit(Element el) {
    if (radius != null && label != null) return;
    final widget = el.widget;
    final box = el.renderObject;
    final sameSize =
        box is RenderBox &&
        box.hasSize &&
        (box.size.width - size.width).abs() < 10 &&
        (box.size.height - size.height).abs() < 10;
    if (widget is SbPressable) {
      label ??= widget.semanticLabel;
      if (sameSize) radius ??= widget.radius;
    } else if (widget is DecoratedBox && sameSize && radius == null) {
      final decoration = widget.decoration;
      if (decoration is BoxDecoration) {
        if (decoration.shape == BoxShape.circle) {
          radius = size.shortestSide / 2;
        } else if (decoration.borderRadius is BorderRadius) {
          radius = (decoration.borderRadius! as BorderRadius).topLeft.x;
        }
      }
    }
    if (depth++ > 40) return;
    el.visitChildElements(visit);
  }

  visit(element);
  return (radius: radius, label: label);
}

SpotTarget? measureTargets(List<Element> elements, RenderBox overlay) {
  Rect? union;
  double? radius;
  String? label;
  for (final e in elements) {
    final box = e.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final topLeft = overlay.globalToLocal(box.localToGlobal(Offset.zero));
    final rect = topLeft & box.size;
    union = union == null ? rect : union.expandToInclude(rect);
    final shape = _shapeOf(e, box.size);
    radius ??= shape.radius;
    label ??= shape.label;
  }
  if (union == null) return null;
  final padding = union.shortestSide > 160 ? 4.0 : 6.0;
  final inflated = union.inflate(padding);
  final base = elements.length > 1 ? SbRadius.m : (radius ?? SbRadius.m);
  return SpotTarget(
    rect: inflated,
    radius: math.min(base + padding, inflated.shortestSide / 2),
    label: label,
  );
}

bool fullyVisible(Rect rect, Size screen, EdgeInsets safe, {double bottomReserve = 0}) =>
    rect.top >= safe.top &&
    rect.left >= 0 &&
    rect.right <= screen.width &&
    rect.bottom <= screen.height - safe.bottom - bottomReserve;

Offset placeCard({
  required Size screen,
  required EdgeInsets safe,
  required Rect? hole,
  required Size card,
  double margin = 12,
  double gap = 12,
}) {
  final x = (screen.width - card.width) / 2;
  final bottom = screen.height - safe.bottom - margin - card.height;
  final top = safe.top + margin;
  if (hole == null || bottom >= hole.bottom + gap) return Offset(x, bottom);
  if (top + card.height <= hole.top - gap) return Offset(x, top);
  final below = screen.height - safe.bottom - hole.bottom;
  final above = hole.top - safe.top;
  final y = below >= above ? hole.bottom + gap : hole.top - gap - card.height;
  return Offset(x, y.clamp(top, math.max(top, bottom)));
}

double cardMaxHeight({required Size screen, required EdgeInsets safe, required Rect? hole}) {
  final full = screen.height - safe.vertical - 24;
  if (hole == null) return full;
  final room = math.max(hole.top - safe.top, screen.height - safe.bottom - hole.bottom) - 24;
  return math.max(room, math.min(full, screen.height * 0.45));
}

class SpotColors {
  const SpotColors({required this.scrim, required this.ring, required this.ringWidth, this.halo});

  final Color scrim;
  final Color ring;
  final double ringWidth;
  final Color? halo;

  factory SpotColors.of(SbTheme sb) {
    if (sb.isSun) {
      return const SpotColors(
        scrim: Color(0xD9000000),
        ring: Color(0xFFF2B632),
        ringWidth: 4,
        halo: Color(0xFFFFFFFF),
      );
    }
    if (sb.isDark) {
      return const SpotColors(scrim: Color(0xC7000000), ring: Color(0xFFF2B632), ringWidth: 3);
    }
    return const SpotColors(scrim: Color(0xB80F1A21), ring: Color(0xFFF2B632), ringWidth: 3);
  }
}

class SpotlightPainter extends CustomPainter {
  SpotlightPainter({
    required this.move,
    required this.pulse,
    required this.from,
    required this.to,
    required this.colors,
  }) : super(repaint: Listenable.merge([move, pulse]));

  final Animation<double> move;
  final Animation<double> pulse;
  final SpotTarget? from;
  final SpotTarget? to;
  final SpotColors colors;

  SpotTarget? get current {
    final a = from;
    final b = to;
    if (b == null) return null;
    if (a == null) return b;
    return SpotTarget.lerp(a, b, Curves.easeOutCubic.transform(move.value));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final screen = Offset.zero & size;
    final target = current;
    final scrim = Paint()..color = colors.scrim;
    if (target == null) {
      canvas.drawRect(screen, scrim);
      return;
    }
    final hole = target.rrect;
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(screen)
        ..addRRect(hole),
      scrim,
    );
    final w = colors.ringWidth;
    final halo = colors.halo;
    if (halo != null) {
      canvas.drawRRect(
        hole.inflate(w + 1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = halo,
      );
    }
    canvas.drawRRect(
      hole.inflate(w / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..color = colors.ring,
    );
    final p = pulse.value;
    if (p > 0 && p < 1) {
      final spread = 4 + 10 * Curves.easeOut.transform(p);
      canvas.drawRRect(
        hole.inflate(spread),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = colors.ring.withValues(alpha: (1 - p) * 0.8),
      );
    }
  }

  @override
  bool shouldRepaint(SpotlightPainter old) =>
      old.from != from || old.to != to || old.colors != colors;
}

class HoleBarrier extends SingleChildRenderObjectWidget {
  const HoleBarrier({super.key, required this.hole, required this.passThrough});

  final RRect? hole;
  final bool passThrough;

  @override
  RenderHoleBarrier createRenderObject(BuildContext context) =>
      RenderHoleBarrier(hole: hole, passThrough: passThrough);

  @override
  void updateRenderObject(BuildContext context, RenderHoleBarrier renderObject) {
    renderObject
      ..hole = hole
      ..passThrough = passThrough;
  }
}

class RenderHoleBarrier extends RenderProxyBox {
  RenderHoleBarrier({RRect? hole, bool passThrough = false}) {
    _hole = hole;
    _passThrough = passThrough;
  }

  RRect? _hole;
  set hole(RRect? value) => _hole = value;

  bool _passThrough = false;
  set passThrough(bool value) => _passThrough = value;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!size.contains(position)) return false;
    final hole = _hole;
    if (_passThrough && hole != null && hole.contains(position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}
