import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/choice_field.dart';
import '../../core/ui/share_feedback.dart';
import '../../i18n/strings.g.dart';
import 'png_export.dart';
import 'stats_charts.dart';
import 'stats_keys.dart';
import 'stats_models.dart';
import 'stats_repository.dart';

final _stamp = DateFormat('dd/MM/yyyy HH:mm');

const _fallbackAreas = [
  ('54', 'Meurthe-et-Moselle'),
  ('55', 'Meuse'),
  ('88', 'Vosges'),
];

List<({String code, String name})> _areaOptions(Reference? reference) {
  final fromReference = reference?.departements ?? const <Departement>[];
  if (fromReference.isNotEmpty) {
    return [for (final d in fromReference) (code: d.code, name: d.name)];
  }
  return [for (final a in _fallbackAreas) (code: a.$1, name: a.$2)];
}

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(statsFiltersProvider);
    final notifier = ref.read(statsFiltersProvider.notifier);
    final bundle = ref.watch(statsBundleProvider);
    final reference = ref.watch(referenceProvider).value;
    final now = ref.watch(clockProvider).now();
    final areas = _areaOptions(reference);
    final f = t.stats.filters;
    final areaName = filters.area == StatsFilters.allAreas
        ? f.all_areas
        : areas
                .where((a) => a.code == filters.area)
                .map((a) => '${a.code} ${a.name}')
                .firstOrNull ??
            filters.area;
    final summary = f.summary(
      year: filters.year?.toString() ?? f.all_years,
      area: areaName,
      species: filters.species == null
          ? f.all_species
          : speciesLabel(filters.species!),
    );

    return Scaffold(
      appBar: AppBar(title: Text(t.stats.title)),
      body: QaId(
        StatsKeys.screen,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ChoiceField<String>(
              qaKey: StatsKeys.filterYear,
              label: f.year,
              value: filters.year?.toString() ?? 'all',
              options: [
                ChoiceOption(value: 'all', label: f.all_years, code: 'all'),
                for (var y = now.year; y >= 2023; y--)
                  ChoiceOption(value: '$y', label: '$y', code: '$y'),
              ],
              onChanged: (v) => notifier.setYear(v == 'all' ? null : int.parse(v)),
            ),
            const SizedBox(height: 12),
            ChoiceField<String>(
              qaKey: StatsKeys.filterArea,
              label: f.area,
              value: filters.area,
              options: [
                ChoiceOption(
                  value: StatsFilters.allAreas,
                  label: f.all_areas,
                  code: 'all',
                ),
                for (final a in areas)
                  ChoiceOption(
                    value: a.code,
                    label: '${a.code} ${a.name}',
                    code: a.code,
                  ),
              ],
              onChanged: notifier.setArea,
            ),
            const SizedBox(height: 12),
            ChoiceField<String>(
              qaKey: StatsKeys.filterSpecies,
              label: f.species,
              value: filters.species ?? 'all',
              options: [
                ChoiceOption(value: 'all', label: f.all_species, code: 'all'),
                for (final s in codes.species)
                  ChoiceOption(value: s, label: speciesLabel(s), code: s),
              ],
              onChanged: (v) => notifier.setSpecies(v == 'all' ? null : v),
            ),
            const SizedBox(height: 16),
            ...bundle.when(
              loading: () => [
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (error, _) => [
                QaId(
                  StatsKeys.loadError,
                  child: Text(
                    error is ApiException && error.isNetwork
                        ? t.common.error_network
                        : t.stats.load_error,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
                const SizedBox(height: 8),
                QaId(
                  StatsKeys.retry,
                  child: OutlinedButton(
                    onPressed: () => ref.invalidate(statsBundleProvider),
                    child: Text(t.common.retry),
                  ),
                ),
              ],
              data: (data) => _content(context, ref, data, filters, summary),
            ),
            const SizedBox(height: 24),
            _ExportsSection(filters: filters),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    WidgetRef ref,
    StatsBundle data,
    StatsFilters filters,
    String summary,
  ) {
    final c = t.stats.charts;
    final cards = <({String name, String title, ChartSpec spec})>[
      (name: 'phenology', title: c.phenology, spec: phenologySpec(data.phenology)),
      (name: 'areas', title: c.areas, spec: areasSpec(data.areas)),
      (name: 'habitats', title: c.habitats, spec: habitatsSpec(data.habitats)),
      (name: 'protections', title: c.protections, spec: protectionsSpec(data.protections)),
      (name: 'years', title: c.years, spec: yearsSpec(data.years)),
      (name: 'effort', title: c.effort, spec: effortSpec(data.effort)),
    ];
    final totals = data.totals;
    final tiles = <(String, String, String)>[
      ('pairs_observed', t.stats.tiles.pairs_observed, '${totals.pairsObserved}'),
      ('nests_success', t.stats.tiles.nests_success, '${totals.nestsSuccess}'),
      ('fledged_total', t.stats.tiles.fledged_total, '${totals.fledgedTotal}'),
      (
        'success_rate',
        t.stats.tiles.success_rate,
        totals.successRate == null ? '—' : '${(totals.successRate! * 100).round()} %',
      ),
      ('nests_located', t.stats.tiles.nests_located, '${totals.nestsLocated}'),
      (
        'nests_with_intervention',
        t.stats.tiles.nests_with_intervention,
        '${totals.nestsWithIntervention}',
      ),
      ('nests_failed', t.stats.tiles.nests_failed, '${totals.nestsFailed}'),
      (
        'fledged_thanks_to_protection',
        t.stats.tiles.fledged_thanks_to_protection,
        '${totals.fledgedThanksToProtection}',
      ),
      ('observations', t.stats.tiles.observations, '${totals.observations}'),
      ('observers', t.stats.tiles.observers, '${totals.observers}'),
    ];
    return [
      if (data.cachedAt != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: QaId(
            StatsKeys.cacheNotice,
            child: Chip(
              avatar: const Icon(Icons.cloud_off, size: 18),
              label: Text(
                t.stats.cache_notice(
                  date: _stamp.format(data.cachedAt!.toLocal()),
                ),
              ),
            ),
          ),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final tile in tiles)
            SizedBox(
              width: 156,
              child: Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      QaId(
                        StatsKeys.tile(tile.$1),
                        child: Text(
                          tile.$3,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      Text(
                        tile.$2,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      for (final card in cards) ...[
        const SizedBox(height: 16),
        _ChartCard(
          name: card.name,
          title: card.title,
          summary: summary,
          spec: card.spec,
          filters: filters,
        ),
      ],
    ];
  }
}

class _ChartCard extends ConsumerStatefulWidget {
  const _ChartCard({
    required this.name,
    required this.title,
    required this.summary,
    required this.spec,
    required this.filters,
  });

  final String name;
  final String title;
  final String summary;
  final ChartSpec spec;
  final StatsFilters filters;

  @override
  ConsumerState<_ChartCard> createState() => _ChartCardState();
}

class _ChartCardState extends ConsumerState<_ChartCard> {
  final _boundary = GlobalKey();

  Future<void> _export() async {
    final bytes = await capturePng(_boundary);
    if (bytes == null || !mounted) return;
    final year = widget.filters.year?.toString() ?? 'toutes-annees';
    await shareFile(
      context,
      ref,
      filename: 'stats-${widget.name}-$year.png',
      bytes: bytes,
      mimeType: 'image/png',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final spec = widget.spec;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        RepaintBoundary(
          key: _boundary,
          child: ColoredBox(
            color: theme.colorScheme.surface,
            child: QaId(
              StatsKeys.chart(widget.name),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title, style: theme.textTheme.titleMedium),
                    Text(widget.summary, style: theme.textTheme.bodySmall),
                    const SizedBox(height: 12),
                    if (spec.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(t.stats.charts.empty),
                      )
                    else ...[
                      SizedBox(height: 220, child: StatsChart(spec: spec)),
                      const SizedBox(height: 8),
                      ChartLegend(series: spec.series),
                      const SizedBox(height: 8),
                      ChartTable(headers: spec.headers, rows: spec.rows),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: QaId(
            StatsKeys.exportPng(widget.name),
            child: TextButton.icon(
              onPressed: spec.isEmpty ? null : _export,
              icon: const Icon(Icons.image_outlined),
              label: Text(t.stats.charts.export_png),
            ),
          ),
        ),
      ],
    );
  }
}

class _ExportsSection extends ConsumerStatefulWidget {
  const _ExportsSection({required this.filters});

  final StatsFilters filters;

  @override
  ConsumerState<_ExportsSection> createState() => _ExportsSectionState();
}

class _ExportsSectionState extends ConsumerState<_ExportsSection> {
  bool _busy = false;

  Future<void> _export(String path, String filename, {required bool dated}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final csv = await ref.read(apiClientProvider).get(
            path,
            (d) => d is String ? d : utf8.decode(d as List<int>),
            query: exportQuery(widget.filters, dated: dated),
            anonymous: true,
          );
      if (!mounted) return;
      await shareFile(
        context,
        ref,
        filename: filename,
        bytes: Uint8List.fromList(utf8.encode(csv)),
        mimeType: 'text/csv',
      );
    } on ApiException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t.stats.exports.error)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = t.stats.exports;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(e.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(e.hint, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            QaId(
              StatsKeys.exportObservations,
              child: OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _export(
                          '/exports/observations.csv',
                          'observations.csv',
                          dated: true,
                        ),
                icon: const Icon(Icons.download),
                label: Text(e.observations),
              ),
            ),
            QaId(
              StatsKeys.exportNests,
              child: OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _export(
                          '/exports/nests.csv',
                          'nests.csv',
                          dated: false,
                        ),
                icon: const Icon(Icons.download),
                label: Text(e.nests),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
