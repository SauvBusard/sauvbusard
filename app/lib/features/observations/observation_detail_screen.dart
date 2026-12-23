import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/map_tiles.dart';
import '../../core/ui/sync_status_chip.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../community/block_dialog.dart';
import '../community/moderation.dart';
import '../community/report_sheet.dart';
import '../history/history_screen.dart';
import '../settings/trash/trash_keys.dart';
import 'media_sync.dart';
import 'media_viewer.dart';
import 'mine_screen.dart' show pendingObservationIdsProvider;
import 'observation_actions.dart';
import 'observation_detail_controller.dart';
import 'observation_view.dart';
import 'observations_keys.dart';
import 'photo_image.dart';

class ObservationDetailScreen extends ConsumerWidget {
  const ObservationDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(observationDetailProvider(id));
    final view = state.view;
    final me = ref.watch(currentUserProvider);
    final blocks = ref.watch(blocksProvider);
    final own = view?.isOwnedBy(me?.id) ?? false;
    final hidden =
        view != null && (view.authorHidden || blocks.isBlocked(view.authorId));
    return QaId(
      ObservationsKeys.detailScreen,
      child: Scaffold(
        backgroundColor: context.sb.colors.background,
        body: Column(
          children: [
            SbAppBar(
              title: t.observations.detail_title,
              leading: SbLeading.back,
              leadingLabel: t.common.back,
              onLeading: () => _back(context),
              actions: [
                const SyncStatusChip(),
                if (view != null)
                  SbOverflowMenu(
                    semanticLabel: t.observations.menu.label,
                    qaKey: ObservationsKeys.detailMore,
                    entries: _menu(
                      context,
                      ref,
                      view,
                      own: own,
                      hidden: hidden,
                    ),
                  ),
              ],
            ),
            Expanded(
              child: view == null
                  ? _Placeholder(loading: state.loading, id: id)
                  : _DetailBody(
                      view: view,
                      state: state,
                      own: own,
                      hidden: hidden,
                      admin: me?.role == 'admin',
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<SbMenuEntry> _menu(
    BuildContext context,
    WidgetRef ref,
    ObservationView view, {
    required bool own,
    required bool hidden,
  }) {
    final canBlock = !own && !hidden && view.authorId != null;
    return [
      if (!own)
        SbMenuEntry(
          label: t.observations.menu.report,
          icon: Icons.flag_outlined,
          qaKey: ObservationsKeys.detailReport,
          onTap: () => showReportSheet(
            context,
            target: ReportTarget.observation,
            targetId: view.id,
            authorId: view.authorId,
            authorPseudonym: view.authorPseudonym,
          ),
        ),
      if (canBlock)
        SbMenuEntry(
          label: t.observations.menu.block,
          icon: Icons.visibility_off_outlined,
          qaKey: ObservationsKeys.detailBlock,
          onTap: () => confirmAndBlock(
            context,
            ref,
            userId: view.authorId!,
            pseudonym: view.authorPseudonym,
          ),
        ),
      if (own && view.local) ...[
        SbMenuEntry(
          label: t.observations.menu.edit,
          icon: Icons.edit_outlined,
          qaKey: ObservationsKeys.detailMenuEdit,
          onTap: () => context.push('/observations/${view.id}/edit'),
        ),
        SbMenuEntry(
          label: t.observations.menu.delete,
          icon: Icons.delete_outline_rounded,
          danger: true,
          qaKey: ObservationsKeys.detailMenuDelete,
          onTap: () => _confirmDelete(context, ref, view.id),
        ),
      ],
    ];
  }
}

void _back(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/mine');
  }
}

Future<void> _confirmDelete(
  BuildContext context,
  WidgetRef ref,
  String id,
) async {
  final confirmed = await showDialog<bool>(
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
  if (confirmed != true || !context.mounted) return;
  await trashObservation(context, ref, id);
  if (!context.mounted) return;
  _back(context);
}

class _Placeholder extends ConsumerWidget {
  const _Placeholder({required this.loading, required this.id});

  final bool loading;
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (loading) {
      return ListView(
        padding: EdgeInsets.all(context.sb.margin),
        children: const [
          SbSkeleton(kind: SbSkeletonKind.card, height: 232),
          SizedBox(height: 16),
          SbSkeleton(width: 220, height: 28),
          SizedBox(height: 16),
          SbSkeleton(kind: SbSkeletonKind.card, height: 140),
          SizedBox(height: 12),
          SbSkeleton(kind: SbSkeletonKind.card, height: 96),
        ],
      );
    }
    return SbEmptyState(
      qaKey: ObservationsKeys.detailError,
      icon: Icons.search_off_rounded,
      title: t.observations.not_found,
      message: t.observations.load_error,
      actionLabel: t.common.retry,
      onAction: () => ref.invalidate(observationDetailProvider(id)),
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({
    required this.view,
    required this.state,
    required this.own,
    required this.hidden,
    required this.admin,
  });

  final ObservationView view;
  final ObservationDetailState state;
  final bool own;
  final bool hidden;
  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final reference = ref.watch(referenceProvider).value;
    final blurKm = ((reference?.blurGridM ?? 5000) / 1000).round();
    final precision = view.exact
        ? (view.gpsAccuracyM != null && view.locationSource != 'map'
              ? t.observations.precision_exact_accuracy(
                  meters: view.gpsAccuracyM!.round(),
                )
              : t.observations.precision_exact)
        : t.observations.precision_blurred(km: blurKm);
    final photos = hidden ? const <PhotoRef>[] : view.photos;
    final videos = hidden ? const <VideoRef>[] : view.videos;
    final summary = [
      sexLabel(view.sex),
      t.observations.summary.count(n: view.count),
      if (view.melanistic) t.observations.summary.melanistic,
    ].join(' · ');
    final canEdit = own && view.local;
    final manageVideos = (own || admin) && videos.isNotEmpty;
    return ListView(
      padding: EdgeInsets.fromLTRB(sb.margin, 12, sb.margin, 32),
      children: [
        if (view.syncError != null) ...[
          SbCard(
            tone: SbTone.danger,
            qaKey: ObservationsKeys.detailSyncError,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.error_outline_rounded, color: c.danger),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.observations.sync_error_title,
                            style: sb.text.label.copyWith(
                              color: c.onDangerContainer,
                            ),
                          ),
                          Text(
                            t.observations.sync_error(message: view.syncError!),
                            style: sb.text.bodySmall.copyWith(
                              color: c.onDangerContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (canEdit) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SbButton(
                      qaKey: ObservationsKeys.detailSyncErrorEdit,
                      label: t.common.edit,
                      kind: SbButtonKind.dangerOutline,
                      onPressed: () =>
                          context.push('/observations/${view.id}/edit'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (state.duplicateIds.isNotEmpty) ...[
          SbCard(
            tone: SbTone.info,
            qaKey: ObservationsKeys.detailDuplicateHint,
            child: Row(
              children: [
                Icon(Icons.content_copy_rounded, color: c.info),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    t.observations.duplicate_hint(
                      count: state.duplicateIds.length,
                    ),
                    style: sb.text.bodySmall.copyWith(color: c.onInfoContainer),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        if (photos.isNotEmpty || videos.isNotEmpty) ...[
          _Hero(view: view, photos: photos, videos: videos, own: own),
          const SizedBox(height: 16),
        ],
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SbSpeciesBadge(
              species: view.species,
              size: 40,
              own: own,
              semanticLabel: speciesLabel(view.species),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  speciesLabel(view.species),
                  style: sb.text.headline,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(summary, style: sb.text.body),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: view.exact
              ? SbStatusPill(
                  qaKey: ObservationsKeys.detailPrecision,
                  icon: Icons.my_location_rounded,
                  label: precision,
                )
              : SbStatusPill(
                  qaKey: ObservationsKeys.detailPrecision,
                  sbIcon: SbIcons.blurCell,
                  tone: SbTone.info,
                  label: precision,
                ),
        ),
        const SizedBox(height: 16),
        _WhenWhere(view: view),
        const SizedBox(height: 12),
        _BehaviourGroup(view: view),
        if (_hasMarking(view)) ...[
          const SizedBox(height: 12),
          _MarkingGroup(view: view),
        ],
        if (view.notes.isNotEmpty && !hidden) ...[
          const SizedBox(height: 12),
          SbFactGroup(
            title: t.observations.groups.notes,
            qaKey: ObservationsKeys.detailNotes,
            children: [
              if (view.underReview)
                Align(
                  alignment: Alignment.centerLeft,
                  child: SbStatusPill(
                    qaKey: ObservationsKeys.photoUnderReview,
                    icon: Icons.hourglass_top_rounded,
                    tone: SbTone.warning,
                    label: t.observations.under_review,
                  ),
                ),
              Opacity(
                opacity: view.underReview ? 0.3 : 1,
                child: Text(view.notes, style: sb.text.body),
              ),
            ],
          ),
        ],
        if (manageVideos) ...[
          const SizedBox(height: 12),
          _VideoManager(view: view, videos: videos),
        ],
        const SizedBox(height: 12),
        _AuthorRow(view: view, hidden: hidden),
        if (!own) ...[
          const SizedBox(height: 12),
          _VoteSection(view: view, state: state),
        ],
        if (_showHistory(ref)) ...[
          const SizedBox(height: 12),
          HistoryOpenRow(path: '/observations/${view.id}/history'),
        ],
        if (view.exact) ...[
          const SizedBox(height: 16),
          SbButton(
            label: t.observations.join_title,
            leading: const Icon(Icons.navigation_rounded),
            expanded: true,
            qaKey: ObservationsKeys.detailJoin,
            onPressed: () => context.push('/join/${view.id}'),
          ),
        ],
        if (canEdit) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SbButton(
                  label: t.common.edit,
                  kind: SbButtonKind.outline,
                  leading: const Icon(Icons.edit_outlined),
                  expanded: true,
                  qaKey: ObservationsKeys.detailEdit,
                  onPressed: () =>
                      context.push('/observations/${view.id}/edit'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SbButton(
                  label: t.common.delete,
                  kind: SbButtonKind.dangerOutline,
                  leading: const Icon(Icons.delete_outline_rounded),
                  expanded: true,
                  qaKey: ObservationsKeys.detailDelete,
                  onPressed: () => _confirmDelete(context, ref, view.id),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  bool _showHistory(WidgetRef ref) {
    if (view.local && ref.watch(pendingObservationIdsProvider).value?.contains(view.id) != false) {
      return false;
    }
    return canOpenHistory(ref.watch(currentUserProvider), view.authorId);
  }

  bool _hasMarking(ObservationView v) =>
      v.tagStatus != 'undefined' ||
      (v.wingTagCode ?? '').isNotEmpty ||
      (v.ringNumber ?? '').isNotEmpty;
}

class _Hero extends ConsumerWidget {
  const _Hero({
    required this.view,
    required this.photos,
    required this.videos,
    required this.own,
  });

  final ObservationView view;
  final List<PhotoRef> photos;
  final List<VideoRef> videos;
  final bool own;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final total = photos.length + videos.length;

    void open(int index) {
      if (index < photos.length) {
        openPhotoViewer(
          context,
          photos: photos,
          index: index,
          authorId: view.authorId,
          authorPseudonym: view.authorPseudonym,
          canReport: !own,
        );
      } else {
        openVideoPlayer(
          context,
          video: videos[index - photos.length],
          authorId: view.authorId,
          authorPseudonym: view.authorPseudonym,
          canReport: !own,
        );
      }
    }

    Widget veil(bool review) => review
        ? Container(
            color: c.surfaceSunken.withValues(alpha: 0.7),
            alignment: Alignment.center,
            child: SbStatusPill(
              qaKey: ObservationsKeys.photoUnderReview,
              icon: Icons.hourglass_top_rounded,
              tone: SbTone.warning,
              label: t.observations.under_review,
            ),
          )
        : const SizedBox.shrink();

    final pages = <Widget>[
      for (var i = 0; i < photos.length; i++)
        QaId(
          ObservationsKeys.detailPhoto(i),
          child: Semantics(
            image: true,
            label: t.observations.photo(n: i + 1),
            onTap: () => open(i),
            child: Stack(
              fit: StackFit.expand,
              children: [
                PhotoImage(photo: photos[i], full: true),
                veil(photos[i].underReview),
                if (!photos[i].sent)
                  Positioned(
                    left: 12,
                    top: 12,
                    child: PhotoWaitingPill(
                      qaKey: ObservationsKeys.detailPhotoWaiting(i),
                    ),
                  ),
              ],
            ),
          ),
        ),
      for (var j = 0; j < videos.length; j++)
        QaId(
          ObservationsKeys.detailVideo(j),
          child: Semantics(
            button: true,
            onTap: () => open(photos.length + j),
            label: t.observations.video_play(
              n: j + 1,
              duration: SbFormat.duration(videos[j].seconds),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                videos[j].posterBytes != null
                    ? Image.memory(
                        videos[j].posterBytes!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      )
                    : UrlImage(
                        url: videos[j].urlPoster ?? videos[j].urlPosterThumb,
                      ),
                Center(
                  child: QaId(
                    ObservationsKeys.detailVideoPlay(j),
                    child: const SizedBox(width: 64, height: 64),
                  ),
                ),
                veil(videos[j].underReview),
              ],
            ),
          ),
        ),
    ];
    return SbMediaHero(
      qaKey: ObservationsKeys.detailPhotos,
      pages: pages,
      semanticLabel: t.observations.media.hero_label(count: total),
      videoDurations: {
        for (var j = 0; j < videos.length; j++)
          photos.length + j: SbFormat.duration(videos[j].seconds),
      },
      onTap: open,
    );
  }
}

class _WhenWhere extends ConsumerWidget {
  const _WhenWhere({required this.view});

  final ObservationView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final online = ref.watch(onlineProvider).value ?? true;
    final local = view.observedAt.toLocal();
    final source = view.locationSource == 'map'
        ? t.observations.source_map
        : t.observations.source_gps;
    final coordinates = SbFormat.coordinates(view.lat, view.lon);
    final Widget miniMap;
    if (!view.exact) {
      miniMap = const SbMiniMap(kind: SbMiniMapKind.blurred, height: 120);
    } else if (!online) {
      miniMap = SbMiniMap(
        kind: SbMiniMapKind.unavailable,
        height: 120,
        message: t.observations.map_unavailable,
      );
    } else {
      final accuracy = view.gpsAccuracyM;
      miniMap = SbMiniMap(
        height: 120,
        semanticLabel: coordinates,
        accuracyRadius: accuracy != null && accuracy > 20
            ? accuracy / 3.15
            : null,
        map: IgnorePointer(
          child: FlutterMap(
            options: MapOptions(
              initialCenter: LatLng(view.lat, view.lon),
              initialZoom: 15,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.none,
              ),
            ),
            children: const [BusardTileLayer()],
          ),
        ),
      );
    }
    return SbFactGroup(
      title: t.observations.groups.when_where,
      children: [
        SbFact(
          label: t.observations.fields.date,
          value: '${SbFormat.longDate(local)}, ${SbFormat.time(local)}',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 140, child: miniMap),
            if (view.exact) ...[
              const SizedBox(width: 12),
              Expanded(
                child: QaId(
                  ObservationsKeys.detailLocationSource,
                  child: Text(
                    t.observations.location_line(
                      coordinates: coordinates,
                      source: source,
                    ),
                    style: sb.text.mono.copyWith(fontSize: 14, color: c.ink),
                  ),
                ),
              ),
            ] else ...[
              const SizedBox(width: 12),
              Expanded(
                child: QaId(
                  ObservationsKeys.detailLocationSource,
                  child: Text(
                    t.observations.blurred_hint,
                    style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

class _BehaviourGroup extends StatelessWidget {
  const _BehaviourGroup({required this.view});

  final ObservationView view;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final icon = SbIcons.all['breeding_${view.breedingIndex}'];
    return SbFactGroup(
      title: t.observations.groups.behaviour,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              SbIcon(icon, size: 28, color: c.ink),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                breedingOptionLabel(view.breedingIndex),
                style: sb.text.body,
              ),
            ),
            if (view.sensitive)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Semantics(
                  label: t.observations.mine.sensitive,
                  child: Icon(Icons.shield_outlined, color: c.warning),
                ),
              ),
          ],
        ),
        if (view.sensitive)
          Text(
            t.observations.sensitive_hint,
            style: sb.text.bodySmall.copyWith(color: c.inkMuted),
          ),
      ],
    );
  }
}

class _MarkingGroup extends StatelessWidget {
  const _MarkingGroup({required this.view});

  final ObservationView view;

  @override
  Widget build(BuildContext context) {
    final tag = view.wingTagCode ?? '';
    final ring = view.ringNumber ?? '';
    return SbFactGroup(
      title: t.observations.groups.marking,
      columns: 2,
      children: [
        SbFact(
          label: t.observations.fields.tag_status,
          value: tagStatusLabel(view.tagStatus),
        ),
        if (tag.isNotEmpty)
          SbFact(
            icon: SbIcons.wingTag,
            label: t.observations.fields.wing_tag,
            value: tag,
            mono: true,
          ),
        if (ring.isNotEmpty)
          SbFact(
            icon: SbIcons.ring,
            label: t.observations.fields.ring,
            value: ring,
            mono: true,
          ),
      ],
    );
  }
}

class _VideoManager extends ConsumerWidget {
  const _VideoManager({required this.view, required this.videos});

  final ObservationView view;
  final List<VideoRef> videos;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    return SbFactGroup(
      title: t.observations.groups.media,
      children: [
        for (var j = 0; j < videos.length; j++)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${t.observations.video(n: j + 1)} · ${SbFormat.duration(videos[j].seconds)}',
                      style: sb.text.body,
                    ),
                  ),
                  SbButton(
                    label: t.common.delete,
                    kind: SbButtonKind.dangerOutline,
                    semanticLabel: t.observations.media.delete_video(n: j + 1),
                    qaKey: ObservationsKeys.detailVideoDelete(j),
                    onPressed: () => _delete(context, ref, videos[j], j),
                  ),
                ],
              ),
              VideoSyncLine(
                videoId: videos[j].id,
                sent: videos[j].sent,
                syncError: videos[j].syncError,
                qaKey: ObservationsKeys.detailVideoSync(j),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    VideoRef video,
    int index,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => SbConfirmDialog(
        title: t.observations.media.delete_title,
        message: t.observations.media.delete_body,
        confirmLabel: t.common.delete,
        cancelLabel: t.common.cancel,
        destructive: true,
        confirmQaKey: ObservationsKeys.detailVideoDeleteConfirm(index),
        cancelQaKey: ObservationsKeys.detailVideoDeleteCancel(index),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final ok = await ref
        .read(observationDetailProvider(view.id).notifier)
        .deleteVideo(video.id);
    if (!context.mounted) return;
    final controller = ref.read(observationDetailProvider(view.id).notifier);
    SbToast.show(
      context,
      message: ok
          ? t.observations.media.deleted
          : t.observations.media.delete_failed,
      qaKey: TrashKeys.toast,
      actionLabel: ok ? t.observations.delete.undo : null,
      actionQaKey: TrashKeys.undo,
      onAction: () => controller.restoreVideo(video.id),
    );
  }
}

class _AuthorRow extends StatelessWidget {
  const _AuthorRow({required this.view, required this.hidden});

  final ObservationView view;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final pseudonym = view.authorPseudonym;
    if (hidden) {
      return SbCard(
        child: QaId(
          ObservationsKeys.detailAuthorHidden,
          child: Row(
            children: [
              const SbAvatar(size: 32, hidden: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t.observations.author_hidden,
                  style: sb.text.body.copyWith(
                    color: c.inkMuted,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (view.authorId == null || pseudonym == null) {
      return SbCard(
        child: QaId(
          ObservationsKeys.detailAuthor,
          child: Row(
            children: [
              const SbAvatar(size: 32, deleted: true),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  t.observations.author_deleted,
                  style: sb.text.body.copyWith(
                    color: c.inkMuted,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return SbCard(
      qaKey: ObservationsKeys.detailAuthor,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      onTap: () => context.push('/users/${view.authorId}'),
      semanticLabel: t.observations.author_open(pseudonym: pseudonym),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: sb.target),
        child: Row(
          children: [
            SbAvatar(name: pseudonym, size: 32),
            const SizedBox(width: 12),
            Expanded(child: Text(pseudonym, style: sb.text.label)),
            Icon(Icons.chevron_right_rounded, color: c.inkMuted),
          ],
        ),
      ),
    );
  }
}

class _VoteButton extends StatelessWidget {
  const _VoteButton({
    required this.qaKey,
    required this.active,
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.onTap,
  });

  final String qaKey;
  final bool active;
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.selectionClick();
                onTap!();
              },
        selected: active,
        radius: SbRadius.s,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: Container(
          constraints: BoxConstraints(minHeight: sb.target),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? c.primaryContainer : Colors.transparent,
            borderRadius: BorderRadius.circular(SbRadius.s),
            border: Border.all(
              color: active ? c.primary : c.lineStrong,
              width: active ? 2 : sb.borderWidth,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                active ? activeIcon : icon,
                size: 20,
                color: active ? c.onPrimaryContainer : c.ink,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: sb.text.label.copyWith(
                    color: active ? c.onPrimaryContainer : c.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VoteButtons extends StatelessWidget {
  const _VoteButtons({required this.up, required this.down});

  final Widget up;
  final Widget down;

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 19;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [up, const SizedBox(height: 8), down],
      );
    }
    return Row(
      children: [
        Expanded(child: up),
        const SizedBox(width: 8),
        Expanded(child: down),
      ],
    );
  }
}

class _VoteSection extends ConsumerWidget {
  const _VoteSection({required this.view, required this.state});

  final ObservationView view;
  final ObservationDetailState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final controller = ref.read(observationDetailProvider(view.id).notifier);
    final failureText = switch (state.voteFailure) {
      VoteFailure.offline => t.observations.vote.offline,
      VoteFailure.own => t.observations.vote.own,
      VoteFailure.limit => t.observations.vote.limit,
      VoteFailure.generic => t.observations.vote.generic,
      null => null,
    };
    final votes = view.votesUp + view.votesDown;
    final onVote = state.voting ? null : controller.vote;
    return SbCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(t.observations.vote_title, style: sb.text.label),
          ),
          const SizedBox(height: 12),
          _VoteButtons(
            up: _VoteButton(
              qaKey: ObservationsKeys.detailVoteUp,
              active: view.myVote == 1,
              icon: Icons.thumb_up_outlined,
              activeIcon: Icons.thumb_up_rounded,
              label: t.observations.vote_up(count: view.votesUp),
              onTap: onVote == null ? null : () => onVote(1),
            ),
            down: _VoteButton(
              qaKey: ObservationsKeys.detailVoteDown,
              active: view.myVote == -1,
              icon: Icons.thumb_down_outlined,
              activeIcon: Icons.thumb_down_rounded,
              label: t.observations.vote_down(count: view.votesDown),
              onTap: onVote == null ? null : () => onVote(-1),
            ),
          ),
          const SizedBox(height: 12),
          QaId(
            ObservationsKeys.detailScore,
            child: Text(
              votes == 0
                  ? t.observations.score_none
                  : t.observations.score(
                      value: SbFormat.decimal(view.score),
                      votes: votes,
                    ),
              style: sb.text.bodySmall.copyWith(color: c.inkMuted),
            ),
          ),
          if (view.myVote != null && !state.voteCounted)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: QaId(
                ObservationsKeys.voteNotCountedHint,
                child: Text(
                  t.observations.vote.not_counted_hint,
                  style: sb.text.caption.copyWith(color: c.inkMuted),
                ),
              ),
            ),
          if (failureText != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  failureText,
                  style: sb.text.bodySmall.copyWith(color: c.danger),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
