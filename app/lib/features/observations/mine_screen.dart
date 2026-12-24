import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/daos.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../glossary/glossary_data.dart';
import 'mine_models.dart';
import 'observation_actions.dart';
import 'observations_keys.dart';

final liveObservationsProvider = StreamProvider<List<Observation>>(
  (ref) => ref.watch(observationsDaoProvider).watchLive(),
);

final pendingObservationIdsProvider = StreamProvider<Set<String>>(
  (ref) =>
      ref.watch(outboxDaoProvider).watchPendingIds(OutboxEntity.observation),
);

final minePhotoCountsProvider = StreamProvider<Map<String, int>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(
    db.photosLocal,
  )..where((p) => p.deletedAt.isNull())).watch().map((rows) {
    final counts = <String, int>{};
    for (final r in rows) {
      final id = r.observationId;
      if (id != null) counts[id] = (counts[id] ?? 0) + 1;
    }
    return counts;
  });
});

class MineScreen extends ConsumerStatefulWidget {
  const MineScreen({super.key});

  @override
  ConsumerState<MineScreen> createState() => _MineScreenState();
}

class _MineScreenState extends ConsumerState<MineScreen> {
  MineFilter _filter = MineFilter.all;
  final _hidden = <String>{};

  Future<void> _delete(MineEntry entry) async {
    setState(() => _hidden.add(entry.id));
    await trashObservation(
      context,
      ref,
      entry.id,
      onUndone: () {
        if (mounted) setState(() => _hidden.remove(entry.id));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final live = ref.watch(liveObservationsProvider);
    final pending = ref.watch(pendingObservationIdsProvider).value ?? const {};
    final counts = ref.watch(minePhotoCountsProvider).value ?? const {};
    final now = ref.watch(clockProvider).now().toLocal();
    return ColoredBox(
      color: sb.colors.background,
      child: live.when(
        loading: () => const Padding(
          padding: EdgeInsets.all(16),
          child: SbSkeleton(kind: SbSkeletonKind.list, count: 6),
        ),
        error: (_, _) => Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SbErrorState(
              qaKey: ObservationsKeys.mineError,
              title: t.observations.mine.load_error,
              retryLabel: t.common.retry,
              onRetry: () => ref.invalidate(liveObservationsProvider),
            ),
          ),
        ),
        data: (items) {
          final all = [
            for (final e in buildEntries(items, pending, counts))
              if (!_hidden.contains(e.id)) e,
          ];
          if (all.isEmpty) {
            return QaId(
              ObservationsKeys.mineEmpty,
              child: SbEmptyState(
                illustration: SbIllustrationKind.field,
                title: t.observations.mine.empty_title,
                message: t.observations.mine.empty_message,
                actionLabel: t.observations.mine.empty_action,
                actionQaKey: ObservationsKeys.mineEmptyAction,
                onAction: () => context.push('/capture'),
              ),
            );
          }
          final shown = [
            for (final e in all)
              if (matchesFilter(e, _filter, now)) e,
          ];
          final days = groupByDay(
            shown,
            now,
            today: t.observations.mine.today,
            yesterday: t.observations.mine.yesterday,
          );
          return Column(
            children: [
              _FilterBar(
                selected: _filter,
                pendingCount: all
                    .where((e) => e.sync == MineSync.pending)
                    .length,
                errorCount: all.where((e) => e.sync == MineSync.error).length,
                onSelected: (f) => setState(() => _filter = f),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () => ref.read(syncEngineProvider).syncNow(),
                  child: shown.isEmpty
                      ? LayoutBuilder(
                          builder: (context, box) => ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            children: [
                              SizedBox(
                                height: box.maxHeight,
                                child: SbEmptyState(
                                  icon: Icons.filter_list_off_rounded,
                                  title:
                                      t.observations.mine.filtered_empty_title,
                                  message: t
                                      .observations
                                      .mine
                                      .filtered_empty_message,
                                  actionLabel:
                                      t.observations.mine.filtered_empty_action,
                                  onAction: () =>
                                      setState(() => _filter = MineFilter.all),
                                ),
                              ),
                            ],
                          ),
                        )
                      : QaId(
                          ObservationsKeys.mineList,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.only(bottom: 24),
                            children: [
                              for (final day in days) ...[
                                _DayHeader(label: day.label),
                                for (final entry in day.entries)
                                  _MineRow(
                                    entry: entry,
                                    onDelete: () => _delete(entry),
                                  ),
                              ],
                            ],
                          ),
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selected,
    required this.pendingCount,
    required this.errorCount,
    required this.onSelected,
  });

  final MineFilter selected;
  final int pendingCount;
  final int errorCount;
  final ValueChanged<MineFilter> onSelected;

  String _label(MineFilter f) {
    final m = t.observations.mine;
    return switch (f) {
      MineFilter.all => m.filter_all,
      MineFilter.pending =>
        pendingCount > 0
            ? '${m.filter_pending} $pendingCount'
            : m.filter_pending,
      MineFilter.error =>
        errorCount > 0 ? '${m.filter_error} $errorCount' : m.filter_error,
      MineFilter.season => m.filter_season,
    };
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Semantics(
      container: true,
      label: t.observations.mine.filters_label,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
        child: Row(
          children: [
            for (final f in MineFilter.values) ...[
              if (f != MineFilter.all) const SizedBox(width: 8),
              _FilterChip(
                label: _label(f),
                selected: f == selected,
                qaKey: ObservationsKeys.mineFilter(f.code),
                onTap: () => onSelected(f),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.qaKey,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final String qaKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final fg = selected ? c.onPrimary : c.ink;
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: onTap,
        selected: selected,
        radius: 24,
        haptic: true,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sb.target),
          child: Center(
            child: Container(
              constraints: const BoxConstraints(minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: selected ? c.primary : c.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected
                      ? c.primary
                      : (sb.isSun ? c.lineStrong : c.line),
                  width: sb.borderWidth,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check_rounded, size: 18, color: fg),
                    const SizedBox(width: 6),
                  ],
                  Text(label, style: sb.text.label.copyWith(color: fg)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Padding(
      padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 4),
      child: Semantics(
        header: true,
        child: Text(
          label.toUpperCase(),
          style: sb.text.caption.copyWith(
            color: sb.colors.inkMuted,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.6,
          ),
        ),
      ),
    );
  }
}

class _MineRow extends StatelessWidget {
  const _MineRow({required this.entry, required this.onDelete});

  final MineEntry entry;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final o = entry.observation;
    final m = t.observations.mine;
    final local = o.observedAt.toLocal();
    final title = m.title_line(
      species: speciesLabel(o.species),
      sex: sexLabel(o.sex),
      count: o.count,
    );
    final meta = [
      SbFormat.time(local),
      breedingLine(o.breedingIndex),
      if (entry.photoCount > 0) m.photos(n: entry.photoCount),
    ].join(' · ');
    final sensitive = o.sensitive || o.breedingIndex >= 3;
    final stateLabel = switch (entry.sync) {
      MineSync.sent => m.sent,
      MineSync.pending => t.observations.pending_sync,
      MineSync.error => m.error_label,
    };
    final syncIcon = switch (entry.sync) {
      MineSync.sent => Icon(Icons.cloud_done_outlined, color: c.inkMuted),
      MineSync.pending => Icon(Icons.cloud_upload_outlined, color: c.accent),
      MineSync.error => Icon(Icons.error_outline_rounded, color: c.danger),
    };
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: sb.isSun ? 80 : 72),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
        child: Row(
          children: [
            SbSpeciesBadge(
              species: o.species,
              size: 40,
              unsynced: entry.sync != MineSync.sent,
              semanticLabel: speciesLabel(o.species),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(title, style: sb.text.label),
                  Text(
                    meta,
                    style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                  ),
                  if (entry.sync == MineSync.error)
                    Text(
                      m.error_label,
                      style: sb.text.bodySmall.copyWith(
                        color: c.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                ],
              ),
            ),
            if (sensitive)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Semantics(
                  label: m.sensitive,
                  child: Icon(Icons.shield_outlined, color: c.inkMuted),
                ),
              ),
            const SizedBox(width: 8),
            QaId(
              ObservationsKeys.mineItemSync(o.id),
              child: Tooltip(message: stateLabel, child: syncIcon),
            ),
          ],
        ),
      ),
    );
    final tappable = SbPressable(
      onTap: () => context.push('/observations/${o.id}'),
      radius: 0,
      scale: false,
      semanticLabel: m.item_label(
        species: speciesLabel(o.species),
        sex: sexLabel(o.sex),
        count: o.count,
        when: SbFormat.dateTime(local),
        state: stateLabel,
      ),
      excludeChildSemantics: true,
      child: row,
    );
    return QaId(
      ObservationsKeys.mineItem(o.id),
      child: Semantics(
        customSemanticsActions: {
          CustomSemanticsAction(label: m.delete): onDelete,
        },
        child: Dismissible(
          key: ValueKey('mine.dismiss.${o.id}'),
          direction: DismissDirection.endToStart,
          onDismissed: (_) => onDelete(),
          background: Container(
            color: c.dangerContainer,
            alignment: Alignment.centerRight,
            padding: EdgeInsets.only(right: sb.margin),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.delete_outline_rounded, color: c.onDangerContainer),
                const SizedBox(width: 8),
                Text(
                  m.delete,
                  style: sb.text.label.copyWith(color: c.onDangerContainer),
                ),
              ],
            ),
          ),
          child: ColoredBox(color: c.background, child: tappable),
        ),
      ),
    );
  }
}
