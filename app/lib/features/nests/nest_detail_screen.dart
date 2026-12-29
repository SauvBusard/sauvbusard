import 'package:busard_media/busard_media.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/image_intake.dart';
import '../../core/device/photo_failure.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/reference/territory.dart';
import '../../core/sync/sync_service.dart' show outsideTerritoryCode;
import '../../core/ui/sync_status_chip.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../capture/media/capture_media.dart';
import '../capture/media/image_intake_text.dart';
import '../capture/media/video_error_text.dart';
import '../capture/video_trim_screen.dart';
import '../community/moderation.dart';
import '../content_rules.dart';
import '../community/report_sheet.dart';
import '../history/history_keys.dart';
import '../history/history_screen.dart';
import 'nest_detail_sections.dart';
import 'nest_lifecycle.dart';
import 'nest_record.dart';
import 'nest_rules.dart';
import 'nest_video_add.dart';
import 'nests_keys.dart';
import 'nests_providers.dart';

class NestDetailScreen extends ConsumerWidget {
  const NestDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(nestDetailProvider(id));
    final data = detail.value;
    final me = ref.watch(currentUserProvider);
    return Column(
      children: [
        SbAppBar(
          title: t.nests.detail_title,
          leading: SbLeading.back,
          leadingLabel: t.common.back,
          onLeading: () =>
              context.canPop() ? context.pop() : context.go('/nests'),
          actions: [
            const SyncStatusChip(),
            if (data != null && canEditNest(me, data.nest))
              QaId(
                NestsKeys.detailEdit,
                child: SbPressable(
                  semanticLabel: t.nests.detail.edit_button,
                  excludeChildSemantics: true,
                  radius: 24,
                  onTap: () async {
                    await ref.read(nestActionsProvider).ensureLocal(data);
                    if (context.mounted) context.push('/nests/$id/edit');
                  },
                  child: SizedBox(
                    width: context.sb.target,
                    height: context.sb.target,
                    child: Icon(
                      Icons.edit_outlined,
                      color: context.sb.colors.ink,
                    ),
                  ),
                ),
              ),
            if (data != null && data.nest.authorId != me?.id)
              SbOverflowMenu(
                qaKey: NestsKeys.detailMore,
                semanticLabel: t.nests.detail.more,
                entries: [
                  SbMenuEntry(
                    qaKey: NestsKeys.detailReport,
                    label: t.nests.detail.report_menu,
                    icon: Icons.flag_outlined,
                    onTap: () => showReportSheet(
                      context,
                      target: ReportTarget.nest,
                      targetId: data.nest.id,
                      authorId: data.nest.authorId,
                      authorPseudonym: data.nest.authorPseudonym,
                    ),
                  ),
                ],
              ),
          ],
        ),
        Expanded(
          child: detail.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(16),
              child: SbSkeleton(kind: SbSkeletonKind.card, count: 3),
            ),
            error: (_, _) => Padding(
              padding: const EdgeInsets.all(16),
              child: SbErrorState(
                qaKey: NestsKeys.detailUnavailable,
                retryQaKey: NestsKeys.retry,
                title: t.nests.detail.unavailable,
                retryLabel: t.nests.detail.retry,
                onRetry: () => ref.invalidate(nestDetailProvider(id)),
              ),
            ),
            data: (data) => data == null
                ? SbEmptyState(
                    illustration: SbIllustrationKind.offline,
                    qaKey: NestsKeys.detailUnavailable,
                    title: t.nests.detail.unavailable,
                    message: t.nests.detail.unavailable_hint,
                  )
                : NestBody(data: data),
          ),
        ),
      ],
    );
  }
}

class NestBody extends ConsumerWidget {
  const NestBody({super.key, required this.data});

  final NestDetailData data;

  Future<void> _transition(
    BuildContext context,
    WidgetRef ref,
    String target,
  ) async {
    ScaffoldMessenger.of(context).clearSnackBars();
    final result = await showSbSheet<({DateTime at, String note})>(
      context: context,
      title: t.nests.detail.transition_sheet_title(
        status: nestStatusLabel(target),
      ),
      builder: (_) => _TransitionSheet(target: target),
    );
    if (result == null || !context.mounted) return;
    final host = Navigator.of(context, rootNavigator: true).context;
    final actions = ref.read(nestActionsProvider);
    final me = ref.read(currentUserProvider);
    final authority = me != null && hasSectorAuthority(me, data.nest);
    final previous = await actions.transition(
      data,
      target,
      note: isFailureStatus(target) ? result.note : null,
      at: result.at,
    );
    if (previous == null || !host.mounted) return;
    final d = t.nests.detail;
    SbToast.show(
      host,
      message: d.status_changed(status: nestStatusLabel(target)),
      actionLabel: d.undo,
      qaKey: NestsKeys.toast,
      actionQaKey: NestsKeys.undo,
      onAction: () async {
        final restored = await actions.undoTransition(
          previous,
          authority: authority,
        );
        if (!restored && host.mounted) {
          SbToast.show(host, message: d.undo_sent, qaKey: NestsKeys.toast);
        }
      },
    );
  }

  Future<void> _confirmThenDelete(
    BuildContext context,
    WidgetRef ref, {
    required String confirmKey,
    required String title,
    required String trashMessage,
    required Future<void> Function() delete,
    required Future<Object?> Function() restore,
  }) async {
    final ok = await showSbConfirm(
      context: context,
      title: title,
      message: t.nests.detail.delete_item_body,
      confirmLabel: t.common.delete,
      cancelLabel: t.common.cancel,
      destructive: true,
      confirmQaKey: confirmKey,
    );
    if (!ok || !context.mounted) return;
    await delete();
    if (!context.mounted) return;
    SbToast.show(
      context,
      message: trashMessage,
      actionLabel: t.nests.detail.undo,
      qaKey: NestsKeys.toast,
      actionQaKey: NestsKeys.undo,
      onAction: () async {
        final result = await restore();
        if (result == false && context.mounted) {
          SbToast.show(context, message: t.nests.detail.restore_failed);
        }
      },
    );
  }

  Future<void> _deleteNest(BuildContext context, WidgetRef ref) async {
    final d = t.nests.detail;
    final ok = await showSbConfirm(
      context: context,
      title: d.delete_title,
      message: d.delete_body,
      confirmLabel: t.common.delete,
      cancelLabel: t.common.cancel,
      destructive: true,
      confirmQaKey: NestsKeys.detailDeleteConfirm,
    );
    if (!ok || !context.mounted) return;
    final actions = ref.read(nestActionsProvider);
    final host = Navigator.of(context, rootNavigator: true).context;
    await actions.ensureLocal(data);
    await actions.deleteNest(data.nest.id);
    if (!context.mounted) return;
    SbToast.show(
      context,
      message: d.trash_nest,
      actionLabel: d.undo,
      qaKey: NestsKeys.toast,
      actionQaKey: NestsKeys.undo,
      onAction: () async {
        try {
          await actions.restoreNest(data.nest.id);
        } on Object {
          if (host.mounted) {
            SbToast.show(host, message: d.restore_failed);
          }
        }
      },
    );
    context.go('/nests');
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async {
    await ref.read(nestActionsProvider).ensureLocal(data);
    if (context.mounted) await context.push(path);
  }

  Future<void> _addPhoto(BuildContext context, WidgetRef ref) async {
    final d = t.nests.detail;
    ScaffoldMessenger.of(context).clearSnackBars();
    final origin = await showSbSheet<PhotoOrigin>(
      context: context,
      title: d.photo_add,
      builder: (sheetContext) => Column(
        children: [
          SbListRow(
            qaKey: NestsKeys.photoSourceCamera,
            title: d.photo_source_camera,
            leading: const Icon(Icons.photo_camera_outlined),
            onTap: () => Navigator.of(sheetContext).pop(PhotoOrigin.camera),
          ),
          SbListRow(
            qaKey: NestsKeys.photoSourceGallery,
            title: d.photo_source_gallery,
            leading: const Icon(Icons.photo_library_outlined),
            onTap: () => Navigator.of(sheetContext).pop(PhotoOrigin.gallery),
          ),
        ],
      ),
    );
    if (origin == null || !context.mounted) return;
    await ref.read(nestActionsProvider).ensureLocal(data);
    try {
      await ref.read(nestActionsProvider).addPhoto(data.nest.id, origin);
    } on Object catch (e, stack) {
      final failure = recordImageFailure(
        ref,
        e,
        origin: origin,
        stage: PhotoStage.pick,
        stack: stack,
      );
      if (context.mounted) {
        SbToast.show(
          context,
          qaKey: NestsKeys.toast,
          message: photoFailureText(
            failure,
            cameraLabel: d.photo_source_camera,
            galleryLabel: d.photo_source_gallery,
          ),
        );
      }
    }
  }

  Future<void> _addVideo(BuildContext context, WidgetRef ref) async {
    final d = t.nests.detail;
    ScaffoldMessenger.of(context).clearSnackBars();
    final origin = await showSbSheet<VideoOrigin>(
      context: context,
      title: d.video_add,
      builder: (sheetContext) => Column(
        children: [
          SbListRow(
            qaKey: NestsKeys.videoSourceCamera,
            title: d.video_source_camera,
            leading: const Icon(Icons.videocam_outlined),
            onTap: () => Navigator.of(sheetContext).pop(VideoOrigin.camera),
          ),
          SbListRow(
            qaKey: NestsKeys.videoSourceGallery,
            title: d.video_source_gallery,
            leading: const Icon(Icons.video_library_outlined),
            onTap: () => Navigator.of(sheetContext).pop(VideoOrigin.gallery),
          ),
        ],
      ),
    );
    if (origin == null || !context.mounted) return;
    final picked = await ref.read(captureVideoSourceProvider).pick(origin);
    if (picked == null || !context.mounted) return;
    final adder = ref.read(nestVideoAdderProvider);
    await ref.read(nestActionsProvider).ensureLocal(data);
    try {
      final probe = await adder.probe(picked.path);
      var start = 0;
      final limit =
          mediaSpec.videoMaxDurationMs + MediaSpec.durationToleranceMs;
      if (probe.durationMs > limit) {
        if (!context.mounted) return;
        final chosen = await context.push<int>(
          '/video-trim',
          extra: VideoTrimArgs(path: picked.path, durationMs: probe.durationMs),
        );
        if (chosen == null) return;
        start = chosen;
      }
      await adder.add(data.nest.id, picked.path, startMs: start, probe: probe);
    } on VideoException catch (e) {
      if (context.mounted && e.code != VideoErrorCode.cancelled) {
        SbToast.show(context, message: videoErrorMessage(e.code.name));
      }
    } catch (_) {
      if (context.mounted) {
        SbToast.show(context, message: videoErrorMessage('encoderFailed'));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final nest = data.nest;
    final sb = context.sb;
    final d = t.nests.detail;
    final editable = canEditNest(me, nest);
    final transitions = allowedTransitions(me, nest);
    final base = '/nests/${nest.id}';
    final now = ref.watch(clockProvider).now();
    final media =
        ref.watch(nestMediaProvider(nest.id)).value ?? const NestMedia();
    final showContact = canSeeFarmerContact(me, nest);
    final actions = ref.read(nestActionsProvider);
    final pendingIds = ref.watch(pendingNestIdsProvider).value;
    final pending = pendingIds?.contains(nest.id) ?? false;
    final showHistory =
        (!data.local || pendingIds?.contains(nest.id) == false) &&
        canOpenHistory(me, nest.authorId);

    final syncError = data.syncError;
    final sections = <Widget>[
      if (syncError != null)
        SbCard(
          tone: SbTone.danger,
          qaKey: NestsKeys.detailSyncError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                d.sync_error_title,
                style: sb.text.label.copyWith(
                  color: sb.colors.onDangerContainer,
                ),
              ),
              QaId(
                NestsKeys.detailSyncReason,
                child: Text(
                  d.sync_error(
                    message: syncError == outsideTerritoryCode
                        ? t.places.refused(
                            territory: ref.watch(territoryProvider).label,
                          )
                        : nestSyncReason(syncError),
                  ),
                  style: sb.text.bodySmall.copyWith(
                    color: sb.colors.onDangerContainer,
                  ),
                ),
              ),
              if (syncError != outsideTerritoryCode)
                Text(
                  d.sync_error_code(code: syncError),
                  style: sb.text.caption.copyWith(
                    color: sb.colors.onDangerContainer,
                  ),
                ),
              if (editable) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: SbButton(
                    qaKey: NestsKeys.detailSyncErrorEdit,
                    label: t.common.edit,
                    kind: SbButtonKind.dangerOutline,
                    onPressed: () => _openForm(context, ref, '$base/edit'),
                  ),
                ),
              ],
            ],
          ),
        ),
      NestHeader(data: data, now: now, pending: pending),
      NextStepCard(
        status: nest.status,
        transitions: transitions,
        compact: me != null && hasSectorAuthority(me, nest),
        onTransition: (s) => _transition(context, ref, s),
      ),
      NestLifecycleCard(data: data),
      NestMapCard(nest: nest),
      LayingGroup(nest: nest),
      VisitsGroup(
        visits: data.visits,
        editable: editable,
        onAdd: () => _openForm(context, ref, '$base/visits/new'),
        onEdit: (v) => _openForm(context, ref, '$base/visits/${v.id}/edit'),
        onDelete: (v) => _confirmThenDelete(
          context,
          ref,
          confirmKey: NestsKeys.itemDeleteConfirm,
          title: d.delete_item_title,
          trashMessage: d.trash_visit,
          delete: () => actions.deleteVisit(v.id),
          restore: () => actions.restoreVisit(v.id),
        ),
      ),
      ChicksGroup(
        chicks: data.chicks,
        editable: editable,
        onAdd: () => _openForm(context, ref, '$base/chicks/new'),
        onEdit: (c) => _openForm(context, ref, '$base/chicks/${c.id}/edit'),
        onDelete: (c) => _confirmThenDelete(
          context,
          ref,
          confirmKey: NestsKeys.itemDeleteConfirm,
          title: d.delete_item_title,
          trashMessage: d.trash_chick,
          delete: () => actions.deleteChick(c.id),
          restore: () => actions.restoreChick(c.id),
        ),
      ),
      if (ProtectionGroup.hasContent(nest)) ProtectionGroup(nest: nest),
      if (showContact || editable)
        FarmerGroup(nest: nest, showContact: showContact),
      MediaGroup(
        media: media,
        editable: editable,
        canDelete: (author) =>
            author == null || author == me?.id || canEditAnyContent(me),
        onAddPhoto: () => _addPhoto(context, ref),
        preparingVideo: ref.watch(
          nestVideoPreparingProvider.select((m) => m[nest.id]),
        ),
        onAddVideo: () => _addVideo(context, ref),
        onDeleteVideo: (video, _) => _confirmThenDelete(
          context,
          ref,
          confirmKey: NestsKeys.videoDeleteConfirm,
          title: d.video_delete_title,
          trashMessage: d.trash_video,
          delete: () => actions.deleteVideo(video.id),
          restore: () => actions.restoreVideo(video, nest.id),
        ),
        onDeletePhoto: (photo, _) => _confirmThenDelete(
          context,
          ref,
          confirmKey: NestsKeys.photoDeleteConfirm,
          title: d.photo_delete_title,
          trashMessage: d.trash_photo,
          delete: () => actions.deletePhoto(photo, nest.id),
          restore: () => actions.restorePhoto(photo, nest.id),
        ),
      ),
      InfoGroups(nest: nest),
      if (showHistory || data.history.isNotEmpty)
        SbFactGroup(
          qaKey: NestsKeys.detailHistory,
          title: d.history_section,
          children: [
            if (data.history.isNotEmpty)
              SbListRow(
                qaKey: NestsKeys.history,
                title: d.history_status_row(n: data.history.length),
                leading: const Icon(Icons.timeline_rounded),
                chevron: true,
                onTap: () => showSbSheet<void>(
                  context: context,
                  title: d.history_title,
                  builder: (_) => HistorySheet(events: data.history),
                ),
              ),
            if (showHistory)
              SbListRow(
                qaKey: HistoryKeys.open,
                title: t.history.open,
                subtitle: t.history.open_hint,
                leading: const Icon(Icons.history_rounded),
                chevron: true,
                onTap: () => context.push('$base/history'),
              ),
          ],
        ),
      if (editable)
        SbButton(
          qaKey: NestsKeys.detailDelete,
          label: d.delete_menu,
          kind: SbButtonKind.dangerOutline,
          expanded: true,
          leading: const Icon(Icons.delete_outline_rounded),
          onPressed: () => _deleteNest(context, ref),
        ),
    ];

    return QaId(
      NestsKeys.detailScreen,
      child: ListView.separated(
        padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 16),
        itemBuilder: (_, i) => sections[i],
      ),
    );
  }
}

class _TransitionSheet extends ConsumerStatefulWidget {
  const _TransitionSheet({required this.target});

  final String target;

  @override
  ConsumerState<_TransitionSheet> createState() => _TransitionSheetState();
}

class _TransitionSheetState extends ConsumerState<_TransitionSheet> {
  DateTime? _date;
  String _note = '';

  @override
  Widget build(BuildContext context) {
    final d = t.nests.detail;
    final failure = isFailureStatus(widget.target);
    final today = ref.read(clockProvider).now();
    final shown = _date ?? today;
    final isToday =
        shown.year == today.year &&
        shown.month == today.month &&
        shown.day == today.day;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbPickerField(
          qaKey: NestsKeys.transitionDate,
          label: d.transition_date,
          value: isToday
              ? '${d.transition_today} · ${SbFormat.date(shown)}'
              : SbFormat.date(shown),
          leading: const Icon(Icons.event_rounded),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: shown,
              firstDate: DateTime(2000),
              lastDate: today,
            );
            if (picked != null) setState(() => _date = picked);
          },
        ),
        const SizedBox(height: 12),
        if (failure) ...[
          SbTextField(
            qaKey: NestsKeys.transitionNote,
            label: d.transition_note_failure,
            maxLines: 3,
            onChanged: (v) => _note = v,
          ),
          const SizedBox(height: 12),
        ],
        SbButton(
          qaKey: NestsKeys.transitionConfirm,
          label: d.confirm,
          expanded: true,
          onPressed: () {
            final at = _date == null || isToday
                ? today
                : DateTime(
                    shown.year,
                    shown.month,
                    shown.day,
                    today.hour,
                    today.minute,
                  );
            Navigator.of(context).pop((at: at.toUtc(), note: _note));
          },
        ),
      ],
    );
  }
}
