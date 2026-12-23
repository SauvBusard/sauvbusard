import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'national_export.dart';
import 'nest_lifecycle.dart';
import 'nests_keys.dart';
import 'nests_providers.dart';

class NestsListScreen extends ConsumerWidget {
  const NestsListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nestsAsync = ref.watch(localNestsProvider);
    final nests = nestsAsync.value ?? const [];
    final pending = ref.watch(pendingNestIdsProvider).value ?? const {};
    final visits = ref.watch(lastVisitsProvider).value ?? const {};
    final filter = ref.watch(nestFilterProvider);
    final now = ref.watch(clockProvider).now();
    final entries = buildNestEntries(
      nests: nests,
      lastVisits: visits,
      pending: pending,
      now: now,
    );
    final shown = [
      for (final e in entries)
        if (matchesFilter(filter, e.nest.status, e.todo)) e,
    ];
    final sb = context.sb;
    final menu = canExportNationalXlsx(ref.watch(currentUserProvider))
        ? Padding(
            padding: EdgeInsets.only(right: sb.margin - 8),
            child: SbOverflowMenu(
              qaKey: NestsKeys.menu,
              semanticLabel: t.nests.menu,
              entries: [
                SbMenuEntry(
                  label: t.nests.national_export.menu,
                  icon: Icons.table_view_outlined,
                  qaKey: NestsKeys.nationalExport,
                  onTap: () => showNationalExportSheet(context),
                ),
              ],
            ),
          )
        : null;

    if (nestsAsync.isLoading && nests.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SbSkeleton(kind: SbSkeletonKind.list, count: 4),
      );
    }

    if (nests.isEmpty) {
      final empty = SbEmptyState(
        illustration: SbIllustrationKind.nest,
        title: t.nests.empty.title,
        message: t.nests.empty.message,
        actionLabel: t.nests.new_,
        onAction: () => context.push('/nests/new'),
        qaKey: NestsKeys.empty,
        actionQaKey: NestsKeys.create,
      );
      if (menu == null) return empty;
      return Column(
        children: [
          Align(alignment: Alignment.centerRight, child: menu),
          Expanded(child: empty),
        ],
      );
    }

    int count(NestFilter f) => entries
        .where((e) => matchesFilter(f, e.nest.status, e.todo))
        .length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: QaId(
        NestsKeys.create,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SbRadius.s),
            boxShadow: sb.floatShadow,
          ),
          child: SbButton(
            label: t.nests.new_,
            leading: const Icon(Icons.add_rounded),
            onPressed: () => context.push('/nests/new'),
          ),
        ),
      ),
      body: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _FilterBar(
                  selected: filter,
                  counts: {for (final f in NestFilter.values) f: count(f)},
                  onSelect: (f) => ref.read(nestFilterProvider.notifier).select(f),
                ),
              ),
              ?menu,
            ],
          ),
          Expanded(
            child: shown.isEmpty
                ? SbEmptyState(
                    icon: Icons.filter_list_rounded,
                    title: t.nests.list.filter_empty,
                    message: t.nests.list.filter_empty_hint,
                    qaKey: NestsKeys.filtered,
                  )
                : QaId(
                    NestsKeys.list,
                    child: ListView.separated(
                      padding: EdgeInsets.fromLTRB(
                        sb.margin,
                        4,
                        sb.margin,
                        96,
                      ),
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) =>
                          _NestCard(entry: shown[index], now: now),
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
  });

  final NestFilter selected;
  final Map<NestFilter, int> counts;
  final ValueChanged<NestFilter> onSelect;

  String _label(NestFilter f) => switch (f) {
    NestFilter.active => t.nests.list.filter.active,
    NestFilter.todo => t.nests.list.filter.todo,
    NestFilter.done => t.nests.list.filter.done,
    NestFilter.all => t.nests.list.filter.all,
  };

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Semantics(
      container: true,
      label: t.nests.list.filters_label,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
        child: Row(
          children: [
            for (final f in NestFilter.values) ...[
              QaId(
                NestsKeys.filter(f.name),
                child: SbPressable(
                  onTap: () => onSelect(f),
                  selected: f == selected,
                  radius: sb.target / 2,
                  semanticLabel: '${_label(f)} ${counts[f]}',
                  excludeChildSemantics: true,
                  child: Container(
                    constraints: BoxConstraints(minHeight: sb.target),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: f == selected ? c.primaryContainer : c.surface,
                      borderRadius: BorderRadius.circular(sb.target / 2),
                      border: Border.all(
                        color: f == selected ? c.primary : c.lineStrong,
                        width: f == selected ? 2 : sb.borderWidth,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (f == selected) ...[
                          Icon(Icons.check_rounded, size: 18, color: c.onPrimaryContainer),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          _label(f),
                          style: sb.text.labelSmall.copyWith(
                            color: f == selected ? c.onPrimaryContainer : c.ink,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${counts[f]}',
                          style: sb.text.labelSmall.copyWith(
                            color: f == selected ? c.onPrimaryContainer : c.inkMuted,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class _NestCard extends StatelessWidget {
  const _NestCard({required this.entry, required this.now});

  final NestListEntry entry;
  final DateTime now;

  String _title() {
    final n = entry.nest;
    final place = [
      if (n.localCode != null && n.localCode!.isNotEmpty)
        PrivacyCapture.text(n.localCode!),
      if (n.lieuDit != null && n.lieuDit!.isNotEmpty) PrivacyCapture.text(n.lieuDit!),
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
    return SbCard(
      qaKey: NestsKeys.item(n.id),
      padding: const EdgeInsets.all(12),
      semanticLabel: t.nests.list.semantic(title: title, status: status, action: action),
      onTap: () => context.push('/nests/${n.id}'),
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
                      maxLines: 2,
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
                  child: Tooltip(
                    message: t.nests.pending_sync,
                    child: Icon(Icons.cloud_upload_outlined, size: 22, color: c.inkMuted),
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
                  size: 16,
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
              if (entry.todo && !large) ...[
                const SizedBox(width: 8),
                SbStatusPill(label: t.nests.list.todo_hint, tone: SbTone.accent),
              ],
            ],
          ),
          if (entry.todo && large) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: SbStatusPill(label: t.nests.list.todo_hint, tone: SbTone.accent),
            ),
          ],
          const SizedBox(height: 10),
          SbLifecycle(
            status: n.status,
            mini: true,
            labels: const {},
            reached: reached,
            semanticLabel: '',
          ),
          const SizedBox(height: 4),
          Text(
            visit,
            style: sb.text.caption.copyWith(color: c.inkMuted),
          ),
        ],
      ),
    );
  }
}
