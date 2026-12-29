import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/reference/territory.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'nest_lifecycle.dart';
import 'nests_keys.dart';
import 'nests_providers.dart';
import 'places.dart' show foldText, gazetteerProvider;

class NestsListScreen extends ConsumerWidget {
  const NestsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nestsAsync = ref.watch(localNestsProvider);
    final nests = nestsAsync.value ?? const [];
    final pending = ref.watch(pendingNestIdsProvider).value ?? const {};
    final visits = ref.watch(lastVisitsProvider).value ?? const {};
    final filter = ref.watch(nestFilterProvider);
    final query = ref.watch(nestSearchProvider);
    final season = ref.watch(nestSeasonProvider);
    final gazetteer = ref.watch(gazetteerProvider).value;
    final now = ref.watch(clockProvider).now();
    final entries = buildNestEntries(
      nests: nests,
      lastVisits: visits,
      pending: pending,
      now: now,
    );
    final territory = ref.watch(territoryProvider);
    final me = ref.watch(currentUserProvider);
    final canFilterOutside = me?.isDataManager ?? false;
    bool outside(NestListEntry e) =>
        e.nest.departementCode != null &&
        !territory.contains(e.nest.departementCode);
    bool matches(NestFilter f, NestListEntry e) =>
        matchesFilter(f, e.nest.status, e.todo, outside: outside(e));
    final filters = [
      for (final f in NestFilter.values)
        if (f != NestFilter.outside || canFilterOutside) f,
    ];
    final seasons = {for (final e in entries) e.nest.seasonYear}.toList()
      ..sort((a, b) => b.compareTo(a));
    final scoped = [
      for (final e in entries)
        if ((season == null || e.nest.seasonYear == season) &&
            nestMatchesSearch(
              e.nest,
              query,
              e.nest.communeInsee == null
                  ? null
                  : gazetteer?.byInsee(e.nest.communeInsee!)?.name,
              foldText,
            ))
          e,
    ];
    final shown = [
      for (final e in scoped)
        if (matches(filter, e)) e,
    ];
    final sb = context.sb;
    if (nestsAsync.hasError && nests.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: SbErrorState(
          qaKey: NestsKeys.listError,
          retryQaKey: NestsKeys.listRetry,
          title: t.nests.list.error_title,
          retryLabel: t.nests.detail.retry,
          onRetry: () => ref.invalidate(localNestsProvider),
        ),
      );
    }

    if (nestsAsync.isLoading && nests.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SbSkeleton(kind: SbSkeletonKind.list, count: 4),
      );
    }

    if (nests.isEmpty) {
      return SbEmptyState(
        illustration: SbIllustrationKind.nest,
        title: t.nests.empty.title,
        message: t.nests.empty.message,
        actionLabel: t.nests.new_,
        onAction: () => context.push('/nests/new'),
        qaKey: NestsKeys.empty,
        actionQaKey: NestsKeys.create,
      );
    }

    int count(NestFilter f) => scoped.where((e) => matches(f, e)).length;
    final filtered = query.trim().isNotEmpty || season != null || filter != NestFilter.all;

    void reset() {
      ref.read(nestFilterProvider.notifier).select(NestFilter.all);
      ref.read(nestSearchProvider.notifier).set('');
      ref.read(nestSeasonProvider.notifier).select(null);
    }

    final search = SbTextField(
      qaKey: NestsKeys.listSearch,
      label: t.nests.list.search_label,
      hideLabel: t.nests.list.search_label,
      hint: t.nests.list.search_hint,
      textInputAction: TextInputAction.search,
      initialValue: query,
      suffix: Icon(Icons.search_rounded, color: sb.colors.inkMuted),
      onChanged: ref.read(nestSearchProvider.notifier).set,
    );
    final create = SbButton(
      label: t.nests.new_short,
      semanticLabel: t.nests.new_,
      leading: const Icon(Icons.add_rounded),
      kind: SbButtonKind.outline,
      qaKey: NestsKeys.create,
      onPressed: () => context.push('/nests/new'),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(sb.margin, 8, sb.margin, 0),
            child: sbTextScale(context) > 1.4
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(alignment: Alignment.centerRight, child: create),
                      const SizedBox(height: 8),
                      search,
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: search),
                      const SizedBox(width: 8),
                      create,
                    ],
                  ),
          ),
          _FilterBar(
            selected: filter,
            counts: {for (final f in filters) f: count(f)},
            filters: filters,
            onSelect: (f) => ref.read(nestFilterProvider.notifier).select(f),
          ),
          if (seasons.length > 1)
            _SeasonBar(
              seasons: seasons,
              selected: season,
              onSelect: ref.read(nestSeasonProvider.notifier).select,
            ),
          Expanded(
            child: shown.isEmpty
                ? SbEmptyState(
                    icon: Icons.filter_list_rounded,
                    title: t.nests.list.filter_empty,
                    message: t.nests.list.filter_empty_hint,
                    actionLabel: filtered ? t.nests.list.reset : null,
                    onAction: filtered ? reset : null,
                    actionQaKey: NestsKeys.listReset,
                    qaKey: NestsKeys.filtered,
                  )
                : QaId(
                    NestsKeys.list,
                    child: ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        sb.margin,
                        4,
                        sb.margin,
                        24,
                      ),
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) => _NestCard(
                        entry: shown[index],
                        now: now,
                        outside: outside(shown[index]),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _FadedRow extends StatelessWidget {
  const _FadedRow({required this.label, required this.children});

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final bg = sb.colors.background;
    return Semantics(
      container: true,
      label: label,
      child: Stack(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: EdgeInsets.fromLTRB(sb.margin, 8, sb.margin + 24, 8),
            child: Row(children: children),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 32,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [bg.withValues(alpha: 0), bg],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selected,
    required this.counts,
    required this.onSelect,
    required this.filters,
  });

  final List<NestFilter> filters;
  final NestFilter selected;
  final Map<NestFilter, int> counts;
  final ValueChanged<NestFilter> onSelect;

  String _label(NestFilter f) => switch (f) {
    NestFilter.active => t.nests.list.filter.active,
    NestFilter.todo => t.nests.list.filter.todo,
    NestFilter.done => t.nests.list.filter.done,
    NestFilter.all => t.nests.list.filter.all,
    NestFilter.outside => t.nests.list.filter.outside,
  };

  @override
  Widget build(BuildContext context) {
    return _FadedRow(
      label: t.nests.list.filters_label,
      children: [
        for (final f in filters) ...[
          SbFilterChip(
            label: _label(f),
            count: counts[f],
            selected: f == selected,
            qaKey: NestsKeys.filter(f.name),
            onTap: () => onSelect(f),
          ),
          const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _SeasonBar extends StatelessWidget {
  const _SeasonBar({
    required this.seasons,
    required this.selected,
    required this.onSelect,
  });

  final List<int> seasons;
  final int? selected;
  final ValueChanged<int?> onSelect;

  @override
  Widget build(BuildContext context) {
    return _FadedRow(
      label: t.nests.list.season_label,
      children: [
        SbFilterChip(
          label: t.nests.list.season_all,
          selected: selected == null,
          qaKey: NestsKeys.listSeasonOption('all'),
          onTap: () => onSelect(null),
        ),
        const SizedBox(width: 8),
        for (final y in seasons) ...[
          SbFilterChip(
            label: '$y',
            selected: selected == y,
            qaKey: NestsKeys.listSeasonOption('$y'),
            onTap: () => onSelect(y),
          ),
          const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _NestCard extends StatelessWidget {
  const _NestCard({
    required this.entry,
    required this.now,
    required this.outside,
  });

  final NestListEntry entry;
  final DateTime now;
  final bool outside;

  String _title() {
    final n = entry.nest;
    final place = [
      if (n.localCode != null && n.localCode!.isNotEmpty) n.localCode!,
      if (n.lieuDit != null && n.lieuDit!.isNotEmpty) n.lieuDit!,
    ].join(' · ');
    return place.isEmpty ? t.nests.list.unnamed : place;
  }

  String _since() {
    final since = entry.since;
    if (since == null) return nestStatusLabel(entry.nest.status);
    final days = now.difference(since).inDays;
    return days <= 0
        ? '${nestStatusLabel(entry.nest.status)} · ${t.nests.list.since_today}'
        : '${nestStatusLabel(entry.nest.status)} · ${t.nests.list.since_days(n: days)}';
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final large = sbTextScale(context) > 1.4;
    final n = entry.nest;
    final reached = {for (final e in entry.history) e.to};
    final action = nextActionLabel(n.status);
    final visit = entry.lastVisit == null
        ? t.nests.list.no_visit
        : t.nests.list.last_visit(
            date: SbFormat.shortDate(entry.lastVisit!.toLocal()),
          );
    final title = _title();
    final status = _since();
    final reason = todoReason(
      status: n.status,
      now: now,
      lastVisit: entry.lastVisit,
      since: entry.since,
    );
    final l = t.nests.list;
    final spoken = [
      l.semantic(
        title: title,
        species: speciesLabel(n.species),
        status: status,
        action: action,
        visit: visit,
      ),
      if (entry.pending) l.semantic_pending,
      ?reason,
      if (outside) l.semantic_outside,
    ].join(', ');
    return SbCard(
      qaKey: NestsKeys.item(n.id),
      padding: const EdgeInsets.all(12),
      semanticLabel: spoken,
      onTap: () => context.push('/nests/${n.id}'),
      child: ExcludeSemantics(
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SbNestBadge(status: n.status, species: n.species),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: large ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: sb.text.titleSmall,
                    ),
                    Text(
                      '${speciesLabel(n.species)} · ${n.seasonYear}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sb.text.caption.copyWith(color: c.inkMuted),
                    ),
                  ],
                ),
              ),
              if (entry.pending)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.cloud_upload_outlined,
                    size: scaledSize(context, 22),
                    color: c.inkMuted,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(status, style: sb.text.label),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 3, right: 4),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  size: scaledSize(context, 16),
                  color: entry.todo ? c.onAccentContainer : c.primary,
                ),
              ),
              Expanded(
                child: Text(
                  action,
                  style: sb.text.bodySmall.copyWith(
                    color: isFinalStatus(n.status) ? c.inkMuted : c.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (reason != null || outside) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (reason != null)
                  SbStatusPill(label: reason, tone: SbTone.accent),
                if (outside)
                  SbStatusPill(
                    label: l.outside,
                    icon: Icons.location_off_outlined,
                    tone: SbTone.neutral,
                  ),
              ],
            ),
          ],
          if (!large) ...[
            const SizedBox(height: 10),
            SbLifecycle(
              status: n.status,
              mini: true,
              labels: const {},
              reached: reached,
              semanticLabel: '',
            ),
          ],
          const SizedBox(height: 4),
          Text(
            visit,
            style: sb.text.caption.copyWith(color: c.inkMuted),
          ),
        ],
        ),
      ),
    );
  }
}
