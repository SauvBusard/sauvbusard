import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';

class ChickAgeGauge extends StatelessWidget {
  const ChickAgeGauge({
    super.key,
    required this.minDays,
    required this.maxDays,
    this.ageDays,
    this.outOfTable = false,
    this.pinnedAtMax = false,
  });

  final int minDays;
  final int maxDays;
  final int? ageDays;
  final bool outOfTable;
  final bool pinnedAtMax;

  double? get _position {
    if (outOfTable) return pinnedAtMax ? 1 : 0;
    final age = ageDays;
    if (age == null) return null;
    return ((age - minDays) / (maxDays - minDays)).clamp(0, 1).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final ui = t.nests.form_ui;
    final age = ageDays;
    final label = outOfTable
        ? ui.age_out(min: '$minDays', max: '$maxDays')
        : age == null
            ? ui.gauge_semantics_empty(min: '$minDays', max: '$maxDays')
            : ui.gauge_semantics(days: '$age', min: '$minDays', max: '$maxDays');
    final endStyle = sb.text.labelSmall.copyWith(color: c.inkMuted);
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 32,
            child: CustomPaint(
              painter: _GaugePainter(
                position: _position,
                weekly: [
                  for (var d = minDays + 1; d < maxDays; d++)
                    if (d % 7 == 0) (d - minDays) / (maxDays - minDays),
                ],
                track: sb.isSun ? c.lineStrong : c.line,
                stop: c.lineStrong,
                tick: c.inkMuted,
                fill: c.primary,
                marker: outOfTable ? c.warning : c.primary,
                halo: c.surface,
                thickness: sb.isSun ? 6 : 4,
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(ui.age_end(days: '$minDays'), style: endStyle),
              Text(ui.age_end(days: '$maxDays'), style: endStyle),
            ],
          ),
        ],
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.position,
    required this.weekly,
    required this.track,
    required this.stop,
    required this.tick,
    required this.fill,
    required this.marker,
    required this.halo,
    required this.thickness,
  });

  final double? position;
  final List<double> weekly;
  final Color track;
  final Color stop;
  final Color tick;
  final Color fill;
  final Color marker;
  final Color halo;
  final double thickness;

  static const _inset = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final width = size.width - 2 * _inset;
    Offset at(double p) => Offset(_inset + width * p, y);
    final base = Paint()
      ..color = track
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(at(0), at(1), base);
    final pos = position;
    if (pos != null && pos > 0) {
      canvas.drawLine(at(0), at(pos), base..color = fill.withValues(alpha: 0.55));
    }
    final stopPaint = Paint()
      ..color = stop
      ..strokeWidth = 2;
    for (final p in [0.0, 1.0]) {
      canvas.drawLine(at(p) + const Offset(0, -9), at(p) + const Offset(0, 9), stopPaint);
    }
    final tickPaint = Paint()
      ..color = tick
      ..strokeWidth = 1.5;
    for (final p in weekly) {
      canvas.drawLine(at(p) + const Offset(0, -6), at(p) + const Offset(0, 6), tickPaint);
    }
    if (pos != null) {
      canvas.drawCircle(at(pos), 12, Paint()..color = halo);
      canvas.drawCircle(at(pos), 9, Paint()..color = marker);
    }
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.position != position ||
      old.marker != marker ||
      old.track != track ||
      old.fill != fill ||
      old.thickness != thickness;
}
