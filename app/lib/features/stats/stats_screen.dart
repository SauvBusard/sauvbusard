import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/reference/territory.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../auth/members_only_notice.dart';
import 'stats_cards.dart';
import 'stats_exports.dart';
import 'stats_filter_bar.dart';
import 'stats_format.dart';
import 'stats_keys.dart';
import 'stats_models.dart';
import 'stats_repository.dart';

const _fallbackAreas = [
  ('54', 'Meurthe-et-Moselle'),
  ('55', 'Meuse'),
  ('88', 'Vosges'),
];

List<({String code, String name})> _areaOptions(Reference? reference) {
  final active = (reference?.territory ?? Territory.fallback).codes;
  final fromReference = [
    for (final d in reference?.departements ?? const <Departement>[])
      if (active.contains(d.code)) d,
  ];
  if (fromReference.isNotEmpty) {
    return [for (final d in fromReference) (code: d.code, name: d.name)];
  }
  return [
    for (final a in _fallbackAreas)
      if (active.contains(a.$1)) (code: a.$1, name: a.$2),
  ];
}

class StatsScreen extends ConsumerWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final filters = ref.watch(statsFiltersProvider);
    final bundle = ref.watch(statsBundleProvider);
    final now = ref.watch(clockProvider).now();
    return QaId(
      StatsKeys.screen,
      child: ListView(
        padding: EdgeInsets.fromLTRB(sb.margin, 12, sb.margin, 32),
        children: [
          Semantics(
            header: true,
            child: Text(t.stats.heading, style: sb.text.title),
          ),
          const SizedBox(height: 4),
          _FilterBar(filters: filters),
          const SizedBox(height: 8),
          ...bundle.when(
            loading: () => const [_LoadingBody()],
            error: (error, _) => [
              if (isMembershipDenial(error))
                const MembersOnlyNotice(qaKey: StatsKeys.membersOnly)
              else
              SbErrorState(
                title: error is ApiException && error.isNetwork
                    ? t.common.error_network
                    : t.stats.load_error,
                retryLabel: t.common.retry,
                onRetry: () => ref.invalidate(statsBundleProvider),
                qaKey: StatsKeys.loadError,
                retryQaKey: StatsKeys.retry,
              ),
            ],
            data: (data) => _content(context, ref, data, filters, now),
          ),
        ],
      ),
    );
  }

  List<Widget> _content(
    BuildContext context,
    WidgetRef ref,
    StatsBundle data,
    StatsFilters filters,
    DateTime now,
  ) {
    final sb = context.sb;
    final totals = data.totals;
    final tiles = t.stats.tiles;
    final short = t.stats.tiles_short;
    final charts = buildCharts(data, filters, now);
    final summary = _summary(ref, filters);
    final year = filters.year?.toString() ?? 'toutes-annees';
    final finished = totals.finishedNests;
    final small = finished > 0 && isSmallSample(finished);
    final rateDetail = finished == 0
        ? t.stats.rate.none
        : '${rateOf(totals.nestsSuccess, finished)}${small ? ' \u00B7 ${t.stats.rate.small}' : ''}';

    final notice = data.cachedAt == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SbNotice(
              message: t.stats.cache_notice(
                date: SbFormat.dateTime(data.cachedAt!.toLocal()),
              ),
              qaKey: StatsKeys.cacheNotice,
            ),
          );

    if (totals.isEmpty && charts.every((c) => c.isEmpty)) {
      return [
        ?notice,
        SizedBox(
          height: 380,
          child: SbEmptyState(
            title: t.stats.charts.empty,
            message: t.stats.charts.empty_hint,
            illustration: SbIllustrationKind.field,
            actionLabel: t.stats.filters.reset,
            onAction: ref.read(statsFiltersProvider.notifier).reset,
            qaKey: StatsKeys.empty,
            actionQaKey: StatsKeys.resetFilters,
          ),
        ),
      ];
    }

    Widget tile(String name, String label, String value, {String? detail, double? ratio, SbStatSize size = SbStatSize.normal}) =>
        SbStatTile(
          label: label,
          value: value,
          detail: detail,
          ratio: ratio,
          size: size,
          valueQaKey: StatsKeys.tile(name),
        );

    return [
      ?notice,
      QaId(
        StatsKeys.tile('fledged_thanks_to_protection'),
        child: SbStatTile(
          size: SbStatSize.hero,
          flightLine: true,
          label: tiles.fledged_total,
          value: SbFormat.integer(totals.fledgedTotal),
          detail: totals.fledgedThanksToProtection > 0
              ? t.stats.hero.protection(
                  n: SbFormat.integer(totals.fledgedThanksToProtection),
                )
              : t.stats.hero.no_protection,
          valueQaKey: StatsKeys.tile('fledged_total'),
        ),
      ),
      const SizedBox(height: 12),
      _TileGrid(
        tiles: [
          tile(
            'success_rate',
            tiles.success_rate,
            rateValue(totals.successRate),
            detail: rateDetail,
            ratio: totals.successRate,
          ),
          tile(
            'pairs_observed',
            tiles.pairs_observed,
            SbFormat.integer(totals.pairsObserved),
          ),
        ],
      ),
      const SizedBox(height: 20),
      SbGroupHeader(label: t.stats.sections.nests),
      const SizedBox(height: 8),
      _TileGrid(
        tiles: [
          tile('nests_located', short.nests_located, SbFormat.integer(totals.nestsLocated), size: SbStatSize.compact),
          tile('nests_with_intervention', short.nests_with_intervention, SbFormat.integer(totals.nestsWithIntervention), size: SbStatSize.compact),
          tile('nests_success', short.nests_success, SbFormat.integer(totals.nestsSuccess), size: SbStatSize.compact),
          tile('nests_failed', short.nests_failed, SbFormat.integer(totals.nestsFailed), size: SbStatSize.compact),
        ],
      ),
      const SizedBox(height: 20),
      SbGroupHeader(label: t.stats.sections.effort),
      const SizedBox(height: 8),
      _TileGrid(
        tiles: [
          tile('observations', tiles.observations, SbFormat.integer(totals.observations), size: SbStatSize.compact),
          tile('observers', tiles.observers, SbFormat.integer(totals.observers), size: SbStatSize.compact),
        ],
      ),
      const SizedBox(height: 20),
      SbGroupHeader(label: t.stats.sections.charts),
      for (final def in charts) ...[
        const SizedBox(height: 12),
        StatsCard(def: def, summary: summary, year: year),
      ],
      const SizedBox(height: 24),
      StatsExports(filters: filters),
      SizedBox(height: sb.margin),
    ];
  }

  String _summary(WidgetRef ref, StatsFilters filters) {
    final f = t.stats.filters;
    final areas = _areaOptions(ref.read(referenceProvider).value);
    final area = filters.area == StatsFilters.allAreas
        ? f.all_areas
        : areas
                .where((a) => a.code == filters.area)
                .map((a) => '${a.code} ${a.name}')
                .firstOrNull ??
            filters.area;
    return f.summary(
      year: filters.year?.toString() ?? f.all_years,
      area: area,
      species: filters.species == null ? f.all_species : speciesLabel(filters.species!),
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.filters});

  final StatsFilters filters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = t.stats.filters;
    final notifier = ref.read(statsFiltersProvider.notifier);
    final now = ref.watch(clockProvider).now();
    final areas = _areaOptions(ref.watch(referenceProvider).value);
    final defaultYear = now.year;

    final areaName = filters.area == StatsFilters.allAreas
        ? f.all_areas
        : areas
                .where((a) => a.code == filters.area)
                .map((a) => '${a.code} ${a.name}')
                .firstOrNull ??
            filters.area;

    Future<void> pickYear() async {
      final v = await showSbOptionSheet<String>(
        context: context,
        title: f.sheet_title(name: f.year.toLowerCase()),
        selected: filters.year?.toString() ?? 'all',
        qaKey: StatsKeys.filterYear,
        options: [
          SbOption(value: 'all', label: f.all_years, code: 'all'),
          for (var y = now.year; y >= 2023; y--) SbOption(value: '$y', label: '$y', code: '$y'),
        ],
      );
      if (v != null) notifier.setYear(v == 'all' ? null : int.parse(v));
    }

    Future<void> pickArea() async {
      final v = await showSbOptionSheet<String>(
        context: context,
        title: f.sheet_title(name: f.area.toLowerCase()),
        selected: filters.area,
        qaKey: StatsKeys.filterArea,
        options: [
          SbOption(value: StatsFilters.allAreas, label: f.all_areas, code: 'all'),
          for (final a in areas)
            SbOption(value: a.code, label: '${a.code} ${a.name}', code: a.code),
        ],
      );
      if (v != null) notifier.setArea(v);
    }

    Future<void> pickSpecies() async {
      final v = await showSbOptionSheet<String>(
        context: context,
        title: f.sheet_title(name: f.species.toLowerCase()),
        selected: filters.species ?? 'all',
        qaKey: StatsKeys.filterSpecies,
        options: [
          SbOption(value: 'all', label: f.all_species, code: 'all'),
          for (final s in codes.species) SbOption(value: s, label: speciesLabel(s), code: s),
        ],
      );
      if (v != null) notifier.setSpecies(v == 'all' ? null : v);
    }

    final maxWidth = MediaQuery.sizeOf(context).width - 2 * context.sb.margin;
    Widget chip(Widget child) => ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: child,
        );
    return Wrap(
      spacing: 8,
      runSpacing: 0,
      children: [
        chip(
          StatsFilterChip(
            qaKey: StatsKeys.filterYear,
            label: f.year,
            value: filters.year?.toString() ?? f.all_years,
            active: filters.year != defaultYear,
            onTap: pickYear,
          ),
        ),
        chip(
          StatsFilterChip(
            qaKey: StatsKeys.filterArea,
            label: f.area,
            value: areaName,
            active: filters.area != StatsFilters.allAreas,
            onTap: pickArea,
          ),
        ),
        chip(
          StatsFilterChip(
            qaKey: StatsKeys.filterSpecies,
            label: f.species,
            value: filters.species == null ? f.all_species : speciesLabel(filters.species!),
            active: filters.species != null,
            onTap: pickSpecies,
          ),
        ),
      ],
    );
  }
}

class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final columns = sbTextScale(context) >= 1.5 ? 1 : 2;
    final rows = <Widget>[];
    for (var i = 0; i < tiles.length; i += columns) {
      final chunk = tiles.sublist(i, (i + columns).clamp(0, tiles.length));
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 12));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: 12),
                Expanded(child: j < chunk.length ? chunk[j] : const SizedBox.shrink()),
              ],
            ],
          ),
        ),
      );
    }
    return Column(children: rows);
  }
}

class _LoadingBody extends StatelessWidget {
  const _LoadingBody();

  @override
  Widget build(BuildContext context) {
    return QaId(
      StatsKeys.loading,
      child: const Column(
        children: [
          SbStatTile(size: SbStatSize.hero, label: '', loading: true),
          SizedBox(height: 12),
          _TileGrid(
            tiles: [
              SbStatTile(label: '', loading: true),
              SbStatTile(label: '', loading: true),
            ],
          ),
          SizedBox(height: 20),
          SbSkeleton(kind: SbSkeletonKind.card, count: 2),
        ],
      ),
    );
  }
}
