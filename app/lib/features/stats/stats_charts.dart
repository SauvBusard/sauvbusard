import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';

class BarItem {
  const BarItem({
    required this.label,
    required this.value,
    required this.caption,
    this.species,
  });

  final String label;
  final int value;
  final String caption;
  final String? species;
}

class ColumnItem {
  const ColumnItem({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final int value;
  final bool highlight;
}

class SparkSeries {
  const SparkSeries(this.label, this.values);

  final String label;
  final List<int> values;
}

void paintPattern(
  Canvas canvas,
  Size size, {
  required SbChartPattern pattern,
  required Color color,
  required Color mark,
  double radius = 4,
}) {
  final rrect = RRect.fromRectAndRadius(
    Offset.zero & size,
    Radius.circular(radius),
  );
  if (pattern == SbChartPattern.outline) {
    canvas.drawRRect(
      rrect.deflate(1),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    return;
  }
  canvas.drawRRect(rrect, Paint()..color = color);
  if (pattern == SbChartPattern.solid) return;
  canvas.save();
  canvas.clipRRect(rrect);
  final line = Paint()
    ..color = mark
    ..strokeWidth = 2
    ..style = PaintingStyle.stroke;
  const step = 7.0;
  final h = size.height;
  if (pattern == SbChartPattern.hatch45 || pattern == SbChartPattern.cross) {
    for (var x = -h; x < size.width + h; x += step) {
      canvas.drawLine(Offset(x, h), Offset(x + h, 0), line);
    }
  }
  if (pattern == SbChartPattern.hatchNeg45 || pattern == SbChartPattern.cross) {
    for (var x = -h; x < size.width + h; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x + h, h), line);
    }
  }
  if (pattern == SbChartPattern.dots) {
    final dot = Paint()..color = mark;
    var row = 0;
    for (var y = 3.0; y < h; y += 5) {
      for (var x = row.isEven ? 3.0 : 6.5; x < size.width; x += 7) {
        canvas.drawCircle(Offset(x, y), 1.4, dot);
      }
      row++;
    }
  }
  canvas.restore();
}

class _PatternPainter extends CustomPainter {
  const _PatternPainter(this.pattern, this.color, this.mark);

  final SbChartPattern pattern;
  final Color color;
  final Color mark;

  @override
  void paint(Canvas canvas, Size size) => paintPattern(
        canvas,
        size,
        pattern: pattern,
        color: color,
        mark: mark,
      );

  @override
  bool shouldRepaint(_PatternPainter old) =>
      old.pattern != pattern || old.color != color || old.mark != mark;
}

class PatternSwatch extends StatelessWidget {
  const PatternSwatch({super.key, required this.species, this.size = 20});

  final String? species;
  final double size;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final token = SbSpecies.of(species);
    return CustomPaint(
      size: Size.square(size),
      painter: _PatternPainter(
        token.pattern,
        sb.speciesColor(species),
        sb.onSpecies(species).withValues(alpha: 0.7),
      ),
    );
  }
}

Widget clampedText(BuildContext context, Widget child) =>
    MediaQuery.withClampedTextScaling(maxScaleFactor: 1.3, child: child);

class HBarsChart extends StatelessWidget {
  const HBarsChart({super.key, required this.items});

  final List<BarItem> items;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final max = items.fold<int>(1, (m, i) => i.value > m ? i.value : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final item in items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Tooltip(
              message: t.stats.charts.tooltip(
                label: item.label,
                value: SbFormat.integer(item.value),
              ),
              triggerMode: TooltipTriggerMode.longPress,
              child: Semantics(
                container: true,
                excludeSemantics: true,
                label: '${item.label}, ${SbFormat.integer(item.value)}, ${item.caption}',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        if (item.species != null) ...[
                          PatternSwatch(species: item.species, size: 16),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          child: Text(
                            item.label,
                            style: sb.text.bodySmall,
                            overflow: TextOverflow.ellipsis,
                            maxLines: 2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          SbFormat.integer(item.value),
                          style: sb.text.label.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    LayoutBuilder(
                      builder: (context, box) {
                        final width = item.value == 0
                            ? 0.0
                            : (box.maxWidth * item.value / max).clamp(6.0, box.maxWidth);
                        return Container(
                          height: 16,
                          alignment: Alignment.centerLeft,
                          decoration: BoxDecoration(
                            color: c.surfaceSunken,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: width == 0
                              ? null
                              : item.species != null
                                  ? CustomPaint(
                                      size: Size(width, 16),
                                      painter: _PatternPainter(
                                        SbSpecies.of(item.species).pattern,
                                        sb.speciesColor(item.species),
                                        sb.onSpecies(item.species).withValues(alpha: 0.7),
                                      ),
                                    )
                                  : Container(
                                      width: width,
                                      decoration: BoxDecoration(
                                        color: c.primary,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                        );
                      },
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.caption,
                      style: sb.text.caption.copyWith(color: c.inkMuted),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class ColumnsChart extends StatelessWidget {
  const ColumnsChart({super.key, required this.items});

  final List<ColumnItem> items;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final max = items.fold<int>(1, (m, i) => i.value > m ? i.value : m);
    final sparse = items.length > 8;
    return Column(
      children: [
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  child: Tooltip(
                    message: t.stats.charts.tooltip(
                      label: items[i].label,
                      value: SbFormat.integer(items[i].value),
                    ),
                    triggerMode: TooltipTriggerMode.longPress,
                    child: Column(
                      children: [
                        SizedBox(
                          height: 18,
                          child: sparse && i.isOdd
                              ? null
                              : Text(
                                  SbFormat.integer(items[i].value),
                                  style: sb.text.caption.copyWith(
                                    color: c.ink,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: items[i].value == 0
                                    ? 0.02
                                    : (items[i].value / max).clamp(0.04, 1.0),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: items[i].highlight ? c.accent : c.primary,
                                    border: items[i].highlight
                                        ? Border.all(color: c.ink, width: 2)
                                        : null,
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(4),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Container(height: 1, color: c.lineStrong),
                        SizedBox(
                          height: 22,
                          child: sparse && i.isOdd
                              ? null
                              : Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Text(
                                    items[i].label,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.visible,
                                    style: sb.text.caption.copyWith(
                                      fontWeight: items[i].highlight
                                          ? FontWeight.w700
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class SparkMultiples extends StatelessWidget {
  const SparkMultiples({
    super.key,
    required this.weeks,
    required this.series,
  });

  final List<int> weeks;
  final List<SparkSeries> series;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    const labelWidth = 112.0;
    const maxWidth = 32.0;
    final ticks = <int>{0, weeks.length - 1};
    for (var i = 4; i < weeks.length - 2; i += 4) {
      ticks.add(i);
    }
    final shown = ticks.toList()..sort();
    return Column(
      children: [
        for (final s in series)
          Expanded(
            child: Row(
              children: [
                SizedBox(
                  width: labelWidth,
                  child: Text(
                    s.label,
                    style: sb.text.caption.copyWith(color: c.ink),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < s.values.length; i++)
                        Expanded(
                          child: Tooltip(
                            message: t.stats.charts.tooltip(
                              label: '${s.label}, ${t.stats.charts.week_short(n: weeks[i])}',
                              value: SbFormat.integer(s.values[i]),
                            ),
                            triggerMode: TooltipTriggerMode.longPress,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 0.5, vertical: 3),
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: FractionallySizedBox(
                                  heightFactor: s.values[i] == 0
                                      ? 0.04
                                      : (s.values[i] / _max(s.values)).clamp(0.08, 1.0),
                                  child: ColoredBox(
                                    color: s.values[i] == 0 ? c.lineStrong : c.primary,
                                    child: const SizedBox(width: double.infinity),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  width: maxWidth,
                  child: Text(
                    SbFormat.integer(_max(s.values)),
                    textAlign: TextAlign.right,
                    style: sb.text.label.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.only(left: labelWidth, right: maxWidth),
          child: Row(
            children: [
              for (var k = 0; k < shown.length; k++) ...[
                if (k > 0) const Spacer(),
                Text(
                  k == 0
                      ? t.stats.charts.week_short(n: weeks[shown[k]])
                      : '${weeks[shown[k]]}',
                  style: sb.text.caption.copyWith(color: c.inkMuted),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  static int _max(List<int> v) =>
      v.fold<int>(1, (m, e) => e > m ? e : m);
}

class SeasonLegend extends StatelessWidget {
  const SeasonLegend({super.key});

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Row(
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: c.accent,
            border: Border.all(color: c.ink, width: 2),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          t.stats.charts.current_season,
          style: sb.text.caption.copyWith(color: c.inkMuted),
        ),
      ],
    );
  }
}
