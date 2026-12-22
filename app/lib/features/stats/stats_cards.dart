import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/share_feedback.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'png_export.dart';
import 'stats_charts.dart';
import 'stats_format.dart';
import 'stats_keys.dart';
import 'stats_models.dart';

class ChartDef {
  const ChartDef({
    required this.name,
    required this.title,
    required this.message,
    required this.headers,
    required this.rows,
    required this.body,
    this.fixedHeight = false,
    this.seasonLegend = false,
    this.smallSample = false,
  });

  final String name;
  final String title;
  final String message;
  final List<String> headers;
  final List<List<String>> rows;
  final Widget body;
  final bool fixedHeight;
  final bool seasonLegend;
  final bool smallSample;

  bool get isEmpty => rows.isEmpty;
}

const _maxBars = 8;

bool _anySmall(Iterable<(int, int)> finished) =>
    finished.any((f) => f.$1 + f.$2 > 0 && isSmallSample(f.$1 + f.$2));

String _habitat(String? code) =>
    code == null ? t.stats.charts.not_filled : habitatLabel(code);

String _protection(String? code) =>
    code == null ? t.stats.charts.not_filled : protectionMethodLabel(code);

BarItem _barOf(String label, int nests, int success, int failed, double? rate) =>
    BarItem(
      label: label,
      value: nests,
      caption: rateCaption(success: success, failed: failed, rate: rate),
    );

ChartDef _breakdown(
  String name,
  String title,
  String message,
  List<BreakdownRow> all,
  String Function(String?) label,
) {
  final s = t.stats.charts.series;
  final sorted = [...all]..sort((a, b) => b.nests.compareTo(a.nests));
  final top = sorted.take(_maxBars).toList();
  final rest = sorted.skip(_maxBars).toList();
  final bars = [
    for (final r in top)
      _barOf(label(r.code), r.nests, r.nestsSuccess, r.nestsFailed, r.successRate),
    if (rest.isNotEmpty)
      _barOf(
        t.stats.charts.others,
        rest.fold(0, (a, r) => a + r.nests),
        rest.fold(0, (a, r) => a + r.nestsSuccess),
        rest.fold(0, (a, r) => a + r.nestsFailed),
        null,
      ),
  ];
  return ChartDef(
    name: name,
    title: title,
    message: message,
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
      for (final r in all)
        [
          r.code ?? '\u2014',
          label(r.code),
          '${r.nests}',
          '${r.nestsSuccess}',
          '${r.nestsFailed}',
          '${r.fledgedTotal}',
          rateValue(r.successRate),
        ],
    ],
    body: HBarsChart(items: bars),
    smallSample: _anySmall([for (final r in all) (r.nestsSuccess, r.nestsFailed)]),
  );
}

List<ChartDef> buildCharts(StatsBundle data, StatsFilters filters, DateTime now) {
  final c = t.stats.charts;
  final s = c.series;
  final m = c.messages;
  String month(int? v) => v == null ? '\u2014' : (t.stats.months['$v'] ?? '$v');

  final weeks = data.phenology;
  final first = weeks.isEmpty ? 0 : weeks.first.week;
  final last = weeks.isEmpty ? 0 : weeks.last.week;
  final byWeek = {for (final w in weeks) w.week: w};
  final axis = [for (var w = first; w <= last && weeks.isNotEmpty; w++) w];
  List<int> pick(int Function(WeekRow) f) =>
      [for (final w in axis) byWeek[w] == null ? 0 : f(byWeek[w]!)];

  final phenology = ChartDef(
    name: 'phenology',
    title: c.phenology,
    message: m.phenology,
    fixedHeight: true,
    headers: [
      c.columns.week,
      s.observations,
      s.breeding_observations,
      s.laying,
      s.fledging,
      s.harvest,
    ],
    rows: [
      for (final r in weeks)
        [
          '${r.week}',
          '${r.observations}',
          '${r.breeding}',
          '${r.laying}',
          '${r.fledging}',
          '${r.harvest}',
        ],
    ],
    body: SparkMultiples(
      weeks: axis,
      series: [
        SparkSeries(s.observations, pick((w) => w.observations)),
        SparkSeries(c.series_short.breeding_observations, pick((w) => w.breeding)),
        SparkSeries(s.laying, pick((w) => w.laying)),
        SparkSeries(s.fledging, pick((w) => w.fledging)),
        SparkSeries(s.harvest, pick((w) => w.harvest)),
      ],
    ),
  );

  final areaRows = [...data.areas]..sort((a, b) => b.nests.compareTo(a.nests));
  final areas = ChartDef(
    name: 'areas',
    title: c.areas,
    message: m.areas,
    headers: [
      c.columns.area,
      s.observations,
      s.nests,
      s.nests_success,
      s.nests_failed,
      s.fledged_total,
      c.columns.success_rate,
    ],
    rows: [
      for (final r in data.areas)
        [
          '${r.code} ${r.name}',
          '${r.observations}',
          '${r.nests}',
          '${r.nestsSuccess}',
          '${r.nestsFailed}',
          '${r.fledgedTotal}',
          rateValue(r.successRate),
        ],
    ],
    body: HBarsChart(
      items: [
        for (final r in areaRows.take(_maxBars))
          _barOf('${r.code} ${r.name}', r.nests, r.nestsSuccess, r.nestsFailed, r.successRate),
      ],
    ),
  );

  final speciesRows = [
    for (final r in data.species)
      if (r.code != null) r,
  ]..sort((a, b) => b.pairsObserved.compareTo(a.pairsObserved));
  final species = ChartDef(
    name: 'species',
    title: c.species,
    message: m.species,
    headers: [
      c.columns.species,
      c.columns.pairs,
      s.nests_success,
      s.nests_failed,
      s.fledged_total,
      c.columns.success_rate,
    ],
    rows: filters.species != null
        ? const []
        : [
            for (final r in speciesRows)
              [
                speciesLabel(r.code!),
                '${r.pairsObserved}',
                '${r.nestsSuccess}',
                '${r.nestsFailed}',
                '${r.fledgedTotal}',
                rateValue(r.successRate),
              ],
          ],
    body: HBarsChart(
      items: [
        for (final r in speciesRows)
          BarItem(
            label: speciesLabel(r.code!),
            value: r.pairsObserved,
            caption: rateCaption(
              success: r.nestsSuccess,
              failed: r.nestsFailed,
              rate: r.successRate,
            ),
            species: r.code,
          ),
      ],
    ),
    smallSample: _anySmall([for (final r in speciesRows) (r.nestsSuccess, r.nestsFailed)]),
  );

  final years = ChartDef(
    name: 'years',
    title: c.years,
    message: m.years,
    fixedHeight: true,
    seasonLegend: data.years.any((y) => y.year == now.year),
    headers: [
      c.columns.year,
      s.observations,
      s.nests,
      s.nests_success,
      s.nests_failed,
      s.fledged_total,
      c.columns.success_rate,
    ],
    rows: [
      for (final r in data.years)
        [
          '${r.year}',
          '${r.observations}',
          '${r.nests}',
          '${r.nestsSuccess}',
          '${r.nestsFailed}',
          '${r.fledgedTotal}',
          rateValue(r.successRate),
        ],
    ],
    body: ColumnsChart(
      items: [
        for (final r in data.years)
          ColumnItem(
            label: '${r.year}',
            value: r.fledgedTotal,
            highlight: r.year == now.year,
          ),
      ],
    ),
  );

  final effort = ChartDef(
    name: 'effort',
    title: c.effort,
    message: m.effort,
    fixedHeight: true,
    headers: [
      c.columns.month,
      s.observers,
      s.observer_days,
      s.observations,
      s.nest_visits,
    ],
    rows: [
      for (final r in data.effort)
        [
          month(r.month),
          '${r.observers}',
          '${r.observerDays}',
          '${r.observations}',
          '${r.nestVisits}',
        ],
    ],
    body: ColumnsChart(
      items: [
        for (final r in data.effort)
          ColumnItem(label: month(r.month), value: r.observations),
      ],
    ),
  );

  return [
    phenology,
    if (filters.species == null && speciesRows.isNotEmpty) species,
    areas,
    _breakdown('habitats', c.habitats, m.habitats, data.habitats, _habitat),
    _breakdown('protections', c.protections, m.protections, data.protections, _protection),
    years,
    effort,
  ];
}

class StatsCard extends ConsumerStatefulWidget {
  const StatsCard({
    super.key,
    required this.def,
    required this.summary,
    required this.year,
  });

  final ChartDef def;
  final String summary;
  final String year;

  @override
  ConsumerState<StatsCard> createState() => _StatsCardState();
}

class _StatsCardState extends ConsumerState<StatsCard> {
  final _boundary = GlobalKey();

  Future<void> _export(DateTime now) async {
    final sb = context.sb;
    final bytes = await capturePng(
      _boundary,
      frame: PngFrame(
        title: widget.def.title,
        subtitle: widget.summary,
        footer:
            '${t.stats.charts.png_footer} \u00B7 ${t.stats.charts.png_date(date: SbFormat.date(now))}',
        background: sb.colors.background,
        ink: sb.colors.ink,
        muted: sb.colors.inkMuted,
        fontFamily: sbFontFamily,
      ),
    );
    if (bytes == null || !mounted) return;
    await shareFile(
      context,
      ref,
      filename: 'stats-${widget.def.name}-${widget.year}.png',
      bytes: bytes,
      mimeType: 'image/png',
    );
  }

  void _showData() {
    final def = widget.def;
    showSbSheet<void>(
      context: context,
      title: t.stats.charts.data_title(chart: def.title),
      builder: (_) => QaId(
        StatsKeys.dataSheet(def.name),
        child: StatsDataTable(headers: def.headers, rows: def.rows),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final def = widget.def;
    final height = sb.isSun ? 240.0 : 200.0;
    final String summaryLabel = '${def.title}. ${def.message}';
    Widget body = def.body;
    if (def.fixedHeight) {
      body = Semantics(
        container: true,
        excludeSemantics: true,
        label: summaryLabel,
        child: SizedBox(
          height: height,
          child: clampedText(context, body),
        ),
      );
    }
    return SbCard(
      qaKey: StatsKeys.chart(def.name),
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(def.title, style: sb.text.titleSmall),
                ),
              ),
              if (!def.isEmpty)
                QaId(
                  StatsKeys.exportPng(def.name),
                  child: SbPressable(
                    onTap: () => _export(DateTime.now()),
                    radius: 24,
                    semanticLabel: t.stats.charts.export_png_label(chart: def.title),
                    excludeChildSemantics: true,
                    child: SizedBox(
                      width: sb.target,
                      height: sb.target,
                      child: Icon(Icons.file_download_outlined, color: c.ink),
                    ),
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 8),
            child: Text(
              def.isEmpty ? t.stats.charts.empty : def.message,
              style: sb.text.bodySmall.copyWith(color: c.inkMuted),
            ),
          ),
          if (!def.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: RepaintBoundary(
                key: _boundary,
                child: ColoredBox(color: c.surface, child: body),
              ),
            ),
            if (def.smallSample)
              Padding(
                padding: const EdgeInsets.only(top: 8, right: 8),
                child: QaId(
                  StatsKeys.smallSample(def.name),
                  child: Text(
                    t.stats.rate.small_hint(n: smallSampleThreshold),
                    style: sb.text.caption.copyWith(color: c.inkMuted),
                  ),
                ),
              ),
            if (def.seasonLegend)
              const Padding(
                padding: EdgeInsets.only(top: 8, bottom: 4),
                child: SeasonLegend(),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: SbButton(
                label: t.stats.charts.see_data,
                kind: SbButtonKind.text,
                onPressed: _showData,
                qaKey: StatsKeys.data(def.name),
              ),
            ),
          ] else
            const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class StatsDataTable extends StatelessWidget {
  const StatsDataTable({super.key, required this.headers, required this.rows});

  final List<String> headers;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final head = sb.text.bodySmall.copyWith(fontWeight: FontWeight.w700);
    final cell = sb.text.bodySmall.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget pad(Widget child, {bool numeric = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Align(
            alignment: numeric ? Alignment.centerRight : Alignment.centerLeft,
            child: child,
          ),
        );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const FixedColumnWidth(124),
        columnWidths: const {0: FixedColumnWidth(136)},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder(
          horizontalInside: BorderSide(color: c.line),
          bottom: BorderSide(color: c.lineStrong),
        ),
        children: [
          TableRow(
            decoration: BoxDecoration(color: c.surfaceSunken),
            children: [
              for (var i = 0; i < headers.length; i++)
                pad(Text(headers[i], style: head, textAlign: i == 0 ? TextAlign.left : TextAlign.right), numeric: i > 0),
            ],
          ),
          for (final row in rows)
            TableRow(
              children: [
                for (var i = 0; i < row.length; i++)
                  pad(Text(row[i], style: cell, textAlign: i == 0 ? TextAlign.left : TextAlign.right), numeric: i > 0),
              ],
            ),
        ],
      ),
    );
  }
}
