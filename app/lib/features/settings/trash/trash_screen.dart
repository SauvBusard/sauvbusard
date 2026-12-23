import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/models.dart';
import '../../../core/api/problem.dart';
import '../../../core/device/providers.dart';
import '../../../core/qa/qa_id.dart';
import '../../../core/ui/ui.dart';
import '../../../i18n/strings.g.dart';
import '../../observations/photo_image.dart';
import '../settings_page.dart';
import 'trash_controller.dart';
import 'trash_keys.dart';

const trashRetentionDays = 90;

class TrashScreen extends ConsumerWidget {
  const TrashScreen({super.key});

  Future<void> _report(
    BuildContext context,
    TrashOutcome outcome,
    String done,
  ) async {
    final message = switch (outcome) {
      TrashOutcome.done => done,
      TrashOutcome.needsParent => t.trash.restore_parent,
      TrashOutcome.offline => t.common.error_network,
      TrashOutcome.failed => t.trash.action_failed,
    };
    SbToast.show(context, message: message);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trash = ref.watch(trashProvider);
    final controller = ref.read(trashProvider.notifier);
    final now = ref.watch(clockProvider).now();
    return QaId(
      TrashKeys.screen,
      child: SettingsPage(
        title: t.trash.title,
        child: TrashBody(
          trash: trash,
          now: now,
          onRetry: () => ref.invalidate(trashProvider),
          onMore: controller.loadMore,
          onRestore: (item) async {
            final outcome = await controller.restore(item);
            if (context.mounted) {
              await _report(context, outcome, t.trash.restored);
            }
          },
          onPurge: (item) async {
            final ok = await showSbConfirm(
              context: context,
              title: t.trash.purge_title,
              message: t.trash.purge_message(label: item.label),
              confirmLabel: t.trash.confirm_purge,
              cancelLabel: t.common.cancel,
              destructive: true,
              confirmQaKey: TrashKeys.purgeConfirm,
              cancelQaKey: TrashKeys.purgeCancel,
            );
            if (!ok) return;
            final outcome = await controller.purge(item);
            if (context.mounted) {
              await _report(context, outcome, t.trash.purged);
            }
          },
          onEmpty: () async {
            final ok = await showSbConfirm(
              context: context,
              title: t.trash.empty_confirm_title,
              message: t.trash.empty_confirm_message,
              confirmLabel: t.trash.confirm_empty,
              cancelLabel: t.common.cancel,
              destructive: true,
              confirmQaKey: TrashKeys.emptyConfirm,
              cancelQaKey: TrashKeys.emptyCancel,
            );
            if (!ok) return;
            final outcome = await controller.emptyAll();
            if (context.mounted) {
              await _report(context, outcome, t.trash.emptied);
            }
          },
        ),
      ),
    );
  }
}

class TrashBody extends StatelessWidget {
  const TrashBody({
    super.key,
    required this.trash,
    required this.now,
    required this.onRestore,
    required this.onPurge,
    required this.onEmpty,
    required this.onRetry,
    required this.onMore,
    this.skeletonDelay = const Duration(milliseconds: 300),
  });

  final AsyncValue<TrashState> trash;
  final DateTime now;
  final ValueChanged<TrashItem> onRestore;
  final ValueChanged<TrashItem> onPurge;
  final VoidCallback onEmpty;
  final VoidCallback onRetry;
  final VoidCallback onMore;
  final Duration skeletonDelay;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final s = t.trash;
    return trash.when(
      loading: () => SbSkeleton(
        kind: SbSkeletonKind.list,
        count: 3,
        appearAfter: skeletonDelay,
      ),
      error: (error, _) {
        final offline = error is ApiException && error.isNetwork;
        return offline
            ? SizedBox(
                height: 360,
                child: SbEmptyState(
                  qaKey: TrashKeys.offline,
                  illustration: SbIllustrationKind.offline,
                  title: s.offline,
                  message: s.offline_hint,
                ),
              )
            : SbErrorState(
                qaKey: TrashKeys.error,
                title: s.error,
                retryLabel: t.common.retry,
                retryQaKey: TrashKeys.errorRetry,
                onRetry: onRetry,
              );
      },
      data: (state) {
        if (state.items.isEmpty) {
          return SizedBox(
            height: 360,
            child: SbEmptyState(
              qaKey: TrashKeys.emptyState,
              illustration: SbIllustrationKind.bin,
              title: s.empty_title,
              message: s.empty_hint,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                s.intro,
                style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: SbButton(
                  qaKey: TrashKeys.empty,
                  label: s.empty_action,
                  kind: SbButtonKind.dangerOutline,
                  leading: const Icon(Icons.delete_sweep_outlined),
                  loading: state.emptying,
                  onPressed: onEmpty,
                ),
              ),
            ),
            SettingsGroup(
              children: [
                for (final item in state.items)
                  TrashRow(
                    item: item,
                    now: now,
                    busy: state.busy.contains(item.id) || state.emptying,
                    onRestore: () => onRestore(item),
                    onPurge: () => onPurge(item),
                  ),
              ],
            ),
            if (state.nextCursor != null)
              Align(
                child: SbButton(
                  qaKey: TrashKeys.more,
                  label: s.more,
                  kind: SbButtonKind.outline,
                  loading: state.loadingMore,
                  onPressed: onMore,
                ),
              ),
          ],
        );
      },
    );
  }
}

IconData _iconFor(TrashType type) => switch (type) {
  TrashType.observation => Icons.visibility_outlined,
  TrashType.nest => Icons.egg_outlined,
  TrashType.nestVisit => Icons.event_note_outlined,
  TrashType.nestChick => Icons.child_care_outlined,
  TrashType.photo => Icons.image_outlined,
  TrashType.video => Icons.videocam_outlined,
  TrashType.fieldDay => Icons.directions_car_outlined,
};

String trashTypeLabel(TrashType type) => switch (type) {
  TrashType.observation => t.trash.type.observation,
  TrashType.nest => t.trash.type.nest,
  TrashType.nestVisit => t.trash.type.nest_visit,
  TrashType.nestChick => t.trash.type.nest_chick,
  TrashType.photo => t.trash.type.photo,
  TrashType.video => t.trash.type.video,
  TrashType.fieldDay => t.trash.type.field_day,
};

String trashDaysLeftLabel(int days) {
  final s = t.trash;
  if (days <= 0) return s.days_left_today;
  return days == 1
      ? s.days_left_one(count: days)
      : s.days_left_other(count: days);
}

class TrashRow extends StatelessWidget {
  const TrashRow({
    super.key,
    required this.item,
    required this.now,
    required this.busy,
    required this.onRestore,
    required this.onPurge,
  });

  final TrashItem item;
  final DateTime now;
  final bool busy;
  final VoidCallback onRestore;
  final VoidCallback onPurge;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final days = item.daysLeft(now);
    final urgent = days <= 7;
    final restore = SbButton(
      qaKey: TrashKeys.restore(item.id),
      label: t.trash.restore,
      kind: SbButtonKind.outline,
      leading: const Icon(Icons.restore_rounded),
      loading: busy,
      onPressed: busy ? null : onRestore,
    );
    final menu = SbOverflowMenu(
      qaKey: TrashKeys.menu(item.id),
      semanticLabel: t.trash.more_actions,
      entries: [
        SbMenuEntry(
          label: t.trash.purge,
          icon: Icons.delete_forever_outlined,
          danger: true,
          qaKey: TrashKeys.purge(item.id),
          onTap: onPurge,
        ),
      ],
    );
    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        QaId(
          TrashKeys.thumb(item.id),
          child: Container(
            width: 48,
            height: 48,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: c.surfaceSunken,
              borderRadius: BorderRadius.circular(SbRadius.s),
            ),
            child: item.urlThumb == null
                ? Icon(_iconFor(item.type), size: 22, color: c.inkMuted)
                : UrlImage(url: item.urlThumb),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                trashTypeLabel(item.type),
                style: sb.text.caption.copyWith(color: c.inkMuted),
              ),
              Text(item.label, style: sb.text.label),
              const SizedBox(height: 2),
              QaId(
                TrashKeys.daysLeft(item.id),
                child: Text(
                  trashDaysLeftLabel(days),
                  style: sb.text.bodySmall.copyWith(
                    color: urgent ? c.danger : c.inkMuted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return QaId(
      TrashKeys.item(item.id),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            const SizedBox(height: 10),
            _TimeLeftBar(fraction: days / trashRetentionDays, urgent: urgent),
            const SizedBox(height: 8),
            Row(children: [restore, const Spacer(), menu]),
          ],
        ),
      ),
    );
  }
}

class _TimeLeftBar extends StatelessWidget {
  const _TimeLeftBar({required this.fraction, required this.urgent});

  final double fraction;
  final bool urgent;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Container(
          height: sb.isSun ? 6 : 4,
          color: c.surfaceSunken,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: fraction.clamp(0.02, 1.0),
            child: ColoredBox(
              color: urgent ? c.danger : c.primary,
              child: const SizedBox.expand(),
            ),
          ),
        ),
      ),
    );
  }
}
