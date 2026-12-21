import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/reference/labels.dart';
import '../../i18n/strings.g.dart';
import 'stats_models.dart';

const seriesColors = <Color>[
  Color(0xFF1F77B4),
  Color(0xFFFF7F0E),
  Color(0xFF2CA02C),
  Color(0xFFD62728),
  Color(0xFF9467BD),
];

class ChartSeries {
  const ChartSeries(this.name, this.color, this.values);

  final String name;
  final Color color;
  final List<double> values;
}

class ChartSpec {
  const ChartSpec({
    required this.labels,
    required this.series,
    required this.headers,
    required this.rows,
    this.isLine = false,
    this.xs,
  });

  final List<String> labels;
  final List<ChartSeries> series;
  final List<String> headers;
  final List<List<String>> rows;
  final bool isLine;
  final List<double>? xs;

  bool get isEmpty => rows.isEmpty;
}

String _rate(double? r) => r == null ? '—' : '${(r * 100).round()} %';

String _habitat(String? code) =>
    code == null ? t.stats.charts.not_filled : habitatLabel(code);

String _protection(String? code) =>
    code == null ? t.stats.charts.not_filled : protectionMethodLabel(code);

ChartSpec phenologySpec(List<WeekRow> rows) {
  final s = t.stats.charts.series;
  return ChartSpec(
    isLine: true,
    labels: [for (final r in rows) '${r.week}'],
    xs: [for (final r in rows) r.week.toDouble()],
    series: [
      ChartSeries(s.observations, seriesColors[0], [for (final r in rows) r.observations.toDouble()]),
      ChartSeries(s.breeding_observations, seriesColors[1], [for (final r in rows) r.breeding.toDouble()]),
      ChartSeries(s.laying, seriesColors[2], [for (final r in rows) r.laying.toDouble()]),
      ChartSeries(s.fledging, seriesColors[3], [for (final r in rows) r.fledging.toDouble()]),
      ChartSeries(s.harvest, seriesColors[4], [for (final r in rows) r.harvest.toDouble()]),
    ],
    headers: [
      t.stats.charts.columns.week,
      s.observations,
      s.breeding_observations,
      s.laying,
      s.fledging,
      s.harvest,
    ],
    rows: [
      for (final r in rows)
        ['${r.week}', '${r.observations}', '${r.breeding}', '${r.laying}', '${r.fledging}', '${r.harvest}'],
    ],
  );
}

ChartSpec areasSpec(List<AreaRow> rows) {
  final s = t.stats.charts.series;
  return ChartSpec(
    labels: [for (final r in rows) r.code],
    series: [
      ChartSeries(s.observations, seriesColors[0], [for (final r in rows) r.observations.toDouble()]),
      ChartSeries(s.nests, seriesColors[1], [for (final r in rows) r.nests.toDouble()]),
      ChartSeries(s.nests_success, seriesColors[2], [for (final r in rows) r.nestsSuccess.toDouble()]),
    ],
    headers: [
      t.stats.charts.columns.area,
      s.observations,
      s.nests,
      s.nests_success,
      s.nests_failed,
      s.fledged_total,
      t.stats.charts.columns.success_rate,
    ],
    rows: [
      for (final r in rows)
        [
          '${r.code} ${r.name}',
          '${r.observations}',
          '${r.nests}',
          '${r.nestsSuccess}',
          '${r.nestsFailed}',
          '${r.fledgedTotal}',
          _rate(r.successRate),
        ],
    ],
  );
}

ChartSpec breakdownSpec(
  List<BreakdownRow> all,
  String Function(String?) label,
) {
  final rows = all.take(10).toList();
  final s = t.stats.charts.series;
  return ChartSpec(
    labels: [for (final r in rows) r.code ?? '—'],
    series: [
      ChartSeries(s.nests, seriesColors[1], [for (final r in rows) r.nests.toDouble()]),
      ChartSeries(s.nests_success, seriesColors[2], [for (final r in rows) r.nestsSuccess.toDouble()]),
      ChartSeries(s.nests_failed, seriesColors[3], [for (final r in rows) r.nestsFailed.toDouble()]),
    ],
    headers: [
      t.stats.charts.columns.code,
      t.stats.charts.columns.label,
      s.nests,
      s.nests_success,
      s.nests_failed,
      s.fledged_total,
      t.stats.charts.columns.success_rate,
    ],
    rows: [
      for (final r in rows)
        [
          r.code ?? '—',
          label(r.code),
          '${r.nests}',
          '${r.nestsSuccess}',
          '${r.nestsFailed}',
          '${r.fledgedTotal}',
          _rate(r.successRate),
        ],
    ],
  );
}

ChartSpec habitatsSpec(List<BreakdownRow> rows) => breakdownSpec(rows, _habitat);

ChartSpec protectionsSpec(List<BreakdownRow> rows) =>
    breakdownSpec(rows, _protection);

ChartSpec yearsSpec(List<YearRow> rows) {
  final s = t.stats.charts.series;
  return ChartSpec(
    labels: [for (final r in rows) '${r.year}'],
    series: [
      ChartSeries(s.nests, seriesColors[1], [for (final r in rows) r.nests.toDouble()]),
      ChartSeries(s.nests_success, seriesColors[2], [for (final r in rows) r.nestsSuccess.toDouble()]),
      ChartSeries(s.fledged_total, seriesColors[0], [for (final r in rows) r.fledgedTotal.toDouble()]),
    ],
    headers: [
      t.stats.charts.columns.year,
      s.observations,
      s.nests,
      s.nests_success,
      s.nests_failed,
      s.fledged_total,
      t.stats.charts.columns.success_rate,
    ],
    rows: [
      for (final r in rows)
        [
          '${r.year}',
          '${r.observations}',
          '${r.nests}',
          '${r.nestsSuccess}',
          '${r.nestsFailed}',
          '${r.fledgedTotal}',
          _rate(r.successRate),
        ],
    ],
  );
}

ChartSpec effortSpec(List<EffortRow> rows) {
  final s = t.stats.charts.series;
  String month(int? m) => m == null ? '—' : (t.stats.months['$m'] ?? '$m');
  return ChartSpec(
    labels: [for (final r in rows) month(r.month)],
    series: [
      ChartSeries(s.observer_days, seriesColors[0], [for (final r in rows) r.observerDays.toDouble()]),
      ChartSeries(s.observations, seriesColors[1], [for (final r in rows) r.observations.toDouble()]),
      ChartSeries(s.nest_visits, seriesColors[2], [for (final r in rows) r.nestVisits.toDouble()]),
    ],
    headers: [
      t.stats.charts.columns.month,
      s.observers,
      s.observer_days,
      s.observations,
      s.nest_visits,
    ],
    rows: [
      for (final r in rows)
        [month(r.month), '${r.observers}', '${r.observerDays}', '${r.observations}', '${r.nestVisits}'],
    ],
  );
}

FlTitlesData _titles(BuildContext context, String Function(double) bottom, double bottomInterval) {
  final style = Theme.of(context).textTheme.labelSmall;
  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 34,
        getTitlesWidget: (value, meta) => value == value.roundToDouble()
            ? SideTitleWidget(
                meta: meta,
                child: Text('${value.toInt()}', style: style),
              )
            : const SizedBox.shrink(),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 26,
        interval: bottomInterval,
        getTitlesWidget: (value, meta) => SideTitleWidget(
          meta: meta,
          child: Text(bottom(value), style: style),
        ),
      ),
    ),
  );
}

class StatsChart extends StatelessWidget {
  const StatsChart({super.key, required this.spec});

  final ChartSpec spec;

  @override
  Widget build(BuildContext context) {
    final grid = FlGridData(
      show: true,
      drawVerticalLine: false,
      getDrawingHorizontalLine: (_) => FlLine(
        color: Theme.of(context).colorScheme.outlineVariant,
        strokeWidth: 0.5,
      ),
    );
    final border = FlBorderData(show: false);
    if (spec.isLine) {
      final xs = spec.xs!;
      return LineChart(
        duration: Duration.zero,
        LineChartData(
          minY: 0,
          gridData: grid,
          borderData: border,
          lineTouchData: const LineTouchData(enabled: false),
          titlesData: _titles(context, (v) => '${v.toInt()}', 4),
          lineBarsData: [
            for (final s in spec.series)
              LineChartBarData(
                spots: [
                  for (var i = 0; i < xs.length; i++) FlSpot(xs[i], s.values[i]),
                ],
                color: s.color,
                barWidth: 2,
                dotData: const FlDotData(show: false),
              ),
          ],
        ),
      );
    }
    final width = spec.series.length > 2 ? 6.0 : 9.0;
    return BarChart(
      duration: Duration.zero,
      BarChartData(
        gridData: grid,
        borderData: border,
        barTouchData: BarTouchData(enabled: false),
        titlesData: _titles(
          context,
          (v) {
            final i = v.toInt();
            return i >= 0 && i < spec.labels.length ? spec.labels[i] : '';
          },
          1,
        ),
        barGroups: [
          for (var i = 0; i < spec.labels.length; i++)
            BarChartGroupData(
              x: i,
              barsSpace: 1,
              barRods: [
                for (final s in spec.series)
                  BarChartRodData(
                    toY: s.values[i],
                    color: s.color,
                    width: width,
                    borderRadius: BorderRadius.zero,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.series});

  final List<ChartSeries> series;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final s in series)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 12, height: 12, color: s.color),
              const SizedBox(width: 4),
              Flexible(child: Text(s.name, style: Theme.of(context).textTheme.labelSmall)),
            ],
          ),
      ],
    );
  }
}

class ChartTable extends StatelessWidget {
  const ChartTable({super.key, required this.headers, required this.rows});

  final List<String> headers;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final head = theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.bold);
    final cell = theme.textTheme.labelSmall;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder(
          horizontalInside: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        children: [
          TableRow(
            children: [
              for (final h in headers)
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: Text(h, style: head),
                ),
            ],
          ),
          for (final row in rows)
            TableRow(
              children: [
                for (final c in row)
                  Padding(
                    padding: const EdgeInsets.all(4),
                    child: Text(c, style: cell),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
