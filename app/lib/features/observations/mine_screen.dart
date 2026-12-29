import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/db/daos.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/reference/territory.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/sync/sync_service.dart' show outsideTerritoryCode;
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

MineMediaCounts _countMedia<T>(
  List<T> rows,
  String? Function(T) observationId,
  bool Function(T) waiting,
) {
  final total = <String, int>{};
  final pending = <String, int>{};
  for (final r in rows) {
    final id = observationId(r);
    if (id == null) continue;
    total[id] = (total[id] ?? 0) + 1;
    if (waiting(r)) pending[id] = (pending[id] ?? 0) + 1;
  }
  return MineMediaCounts(total: total, waiting: pending);
}

final minePhotoCountsProvider = StreamProvider<MineMediaCounts>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(
    db.photosLocal,
  )..where((p) => p.deletedAt.isNull())).watch().map(
    (rows) =>
        _countMedia(rows, (r) => r.observationId, (r) => r.uploadedAt == null),
  );
});

final mineVideoCountsProvider = StreamProvider<MineMediaCounts>((ref) {
  final db = ref.watch(appDatabaseProvider);
  return (db.select(
    db.videosLocal,
  )..where((v) => v.deletedAt.isNull())).watch().map(
    (rows) =>
        _countMedia(rows, (r) => r.observationId, (r) => r.readyAt == null),
  );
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
    final photos =
        ref.watch(minePhotoCountsProvider).value ?? const MineMediaCounts();
    final videos =
        ref.watch(mineVideoCountsProvider).value ?? const MineMediaCounts();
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
            for (final e in buildEntries(
              items,
              pending,
              photos.total,
              videoCounts: videos.total,
              waitingPhotos: photos.waiting,
              waitingVideos: videos.waiting,
            ))
              if (!_hidden.contains(e.id)) e,
          ];
          if (all.isEmpty) {
            return QaId(
              ObservationsKeys.mineEmpty,
              child: Column(
                children: [
                  Expanded(
                    child: SbEmptyState(
                      illustration: SbIllustrationKind.field,
                      title: t.observations.mine.empty_title,
                      message: t.observations.mine.empty_message,
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, 16),
                    child: SbButton(
                      label: t.observations.mine.empty_action,
                      kind: SbButtonKind.tonal,
                      qaKey: ObservationsKeys.mineEmptyAction,
                      onPressed: () => context.push('/capture'),
                    ),
                  ),
                ],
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
              _UnsentBanner(
                count: all.where((e) => e.sync != MineSync.sent).length,
              ),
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

class _UnsentBanner extends ConsumerWidget {
  const _UnsentBanner({required this.count});

  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (count == 0) return const SizedBox.shrink();
    final sb = context.sb;
    final c = sb.colors;
    final m = t.observations.mine;
    final online = ref.watch(onlineProvider).value ?? true;
    return QaId(
      ObservationsKeys.mineUnsentBanner,
      child: Container(
        width: double.infinity,
        color: c.surfaceSunken,
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(m.unsent_banner(n: count), style: sb.text.label),
            if (!online) ...[
              const SizedBox(height: 4),
              Text(
                m.send_offline,
                style: sb.text.bodySmall.copyWith(color: c.inkMuted),
              ),
            ],
            const SizedBox(height: 8),
            SbButton(
              label: m.send_now,
              kind: SbButtonKind.tonal,
              qaKey: ObservationsKeys.mineSendNow,
              onPressed: online
                  ? () => ref.read(syncEngineProvider).syncNow()
                  : null,
            ),
          ],
        ),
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
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in MineFilter.values)
              IntrinsicWidth(
                child: SbFilterChip(
                  label: _label(f),
                  selected: f == selected,
                  qaKey: ObservationsKeys.mineFilter(f.code),
                  onTap: () => onSelected(f),
                ),
              ),
          ],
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
          label,
          style: sb.text.caption.copyWith(
            color: sb.colors.inkMuted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _MineRow extends ConsumerWidget {
  const _MineRow({required this.entry, required this.onDelete});

  final MineEntry entry;
  final VoidCallback onDelete;

  Future<bool> _confirm(BuildContext context) async {
    if (entry.sync == MineSync.sent) return true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => SbConfirmDialog(
        title: t.observations.delete.title,
        message: t.observations.delete.body,
        confirmLabel: t.common.delete,
        cancelLabel: t.common.cancel,
        destructive: true,
        confirmQaKey: ObservationsKeys.detailDeleteConfirm,
        cancelQaKey: ObservationsKeys.detailDeleteCancel,
      ),
    );
    return ok == true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final o = entry.observation;
    final m = t.observations.mine;
    final local = o.observedAt.toLocal();
    final scale = sbTextScale(context).clamp(1.0, 1.6);
    final iconSize = (sb.isSun ? 28.0 : 24.0) * scale;
    final title = [
      speciesLabel(o.species),
      if (o.sex != 'unknown') sexLabel(o.sex),
      t.observations.summary.count(n: o.count),
    ].join(' · ');
    final meta = [
      SbFormat.time(local),
      breedingLabel(o.breedingIndex),
      if (entry.photoCount > 0) m.photos(n: entry.photoCount),
      if (entry.videoCount > 0) m.videos(n: entry.videoCount),
    ].join(' · ');
    final nestLabel = o.breedingIndex >= codes.sensitiveBreedingIndex
        ? breedingGroupLabel(breedingGroupOf(o.breedingIndex))
        : o.sensitive
        ? m.sensitive
        : null;
    final waiting = [
      if (entry.waitingPhotos > 0) m.waiting_photos(n: entry.waitingPhotos),
      if (entry.waitingVideos > 0) m.waiting_videos(n: entry.waitingVideos),
    ];
    final pendingLabel = waiting.isEmpty
        ? t.observations.pending_sync
        : waiting.join(' · ');
    final stateLabel = switch (entry.sync) {
      MineSync.sent => m.sent,
      MineSync.pending => pendingLabel,
      MineSync.error => m.error_label,
    };
    final reason = o.syncError == null
        ? null
        : o.syncError == outsideTerritoryCode
        ? t.places.refused(territory: ref.watch(territoryProvider).label)
        : o.syncError!;
    final syncIcon = switch (entry.sync) {
      MineSync.sent => Icon(
        Icons.cloud_done_outlined,
        size: iconSize,
        color: c.inkMuted,
      ),
      MineSync.pending => Icon(
        Icons.cloud_upload_outlined,
        size: iconSize,
        color: c.ink,
      ),
      MineSync.error => Icon(
        Icons.error_outline_rounded,
        size: iconSize,
        color: c.danger,
      ),
    };
    final row = ConstrainedBox(
      constraints: BoxConstraints(minHeight: sb.isSun ? 80 : 72),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
        child: Row(
          children: [
            SbSpeciesBadge(
              species: o.species,
              size: 40 * scale,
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
                  if (entry.sync == MineSync.error) ...[
                    Text(
                      m.error_label,
                      style: sb.text.bodySmall.copyWith(
                        color: c.danger,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (reason != null)
                      Text(
                        t.observations.sync_error(message: reason),
                        style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                      ),
                  ],
                  if (entry.sync == MineSync.pending || nestLabel != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (entry.sync == MineSync.pending)
                            SbStatusPill(
                              label: pendingLabel,
                              icon: Icons.cloud_upload_outlined,
                              tone: SbTone.warning,
                            ),
                          if (nestLabel != null)
                            SbStatusPill(
                              label: nestLabel,
                              icon: Icons.egg_alt_rounded,
                              outlined: true,
                            ),
                        ],
                      ),
                    ),
                ],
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
        title: title,
        when: SbFormat.dateTime(local),
        state: nestLabel == null ? stateLabel : '$stateLabel, $nestLabel',
      ),
      excludeChildSemantics: true,
      child: row,
    );
    return QaId(
      ObservationsKeys.mineItem(o.id),
      child: Semantics(
        customSemanticsActions: {
          CustomSemanticsAction(label: m.delete): () async {
            if (await _confirm(context)) onDelete();
          },
        },
        child: Dismissible(
          key: ValueKey('mine.dismiss.${o.id}'),
          direction: DismissDirection.endToStart,
          confirmDismiss: (_) => _confirm(context),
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
