import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../qa/qa_id.dart';
import '../reference/labels.dart';
import '../reference/territory.dart';
import '../sync/pending_items.dart';
import '../sync/sync_service.dart' show outsideTerritoryCode;
import '../sync/sync_engine.dart';
import '../sync/video_messages.dart';
import '../sync/video_progress.dart';
import 'ui.dart';

abstract final class SyncQueueKeys {
  static const sheet = 'sync.queue';
  static const empty = 'sync.queue.empty';
  static const retry = 'sync.queue.retry';

  static String item(String id) => 'sync.queue.item.$id';
}

Future<void> showSyncQueueSheet(BuildContext context) {
  return showSbSheet<void>(
    context: context,
    title: t.sync.queue.title,
    builder: (_) => const SyncQueueSheet(),
  );
}

class SyncQueueSheet extends ConsumerWidget {
  const SyncQueueSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final items = ref.watch(pendingItemsProvider).value ?? const [];
    final progress = ref.watch(videoUploadProgressProvider);
    return QaId(
      SyncQueueKeys.sheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (items.isEmpty)
            QaId(
              SyncQueueKeys.empty,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  t.sync.queue.empty,
                  style: sb.text.body.copyWith(color: sb.colors.inkMuted),
                ),
              ),
            )
          else
            for (final item in items)
              _Row(item: item, fraction: progress[item.id]?.fraction),
          const SizedBox(height: 12),
          SbButton(
            qaKey: SyncQueueKeys.retry,
            label: t.sync.queue.retry,
            expanded: true,
            onPressed: () => ref.read(syncEngineProvider).syncNow(),
          ),
        ],
      ),
    );
  }
}

class _Row extends ConsumerWidget {
  const _Row({required this.item, this.fraction});

  final PendingItem item;
  final double? fraction;

  String get _kind => switch (item.kind) {
    PendingKind.observation => t.sync.queue.kind.observation,
    PendingKind.nest => t.sync.queue.kind.nest,
    PendingKind.visit => t.sync.queue.kind.visit,
    PendingKind.chick => t.sync.queue.kind.chick,
    PendingKind.fieldDay => t.sync.queue.kind.field_day,
    PendingKind.photo => t.sync.queue.kind.photo,
    PendingKind.video => t.sync.queue.kind.video,
  };

  String get _title {
    final detail = item.detail;
    if (detail == null || detail.isEmpty) return _kind;
    final label = item.kind == PendingKind.observation
        ? speciesLabel(detail)
        : detail;
    return '$_kind · $label';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final error = item.error;
    final String state;
    if (error == null) {
      state = fraction == null
          ? t.sync.queue.waiting
          : t.sync.video_progress(percent: (fraction! * 100).round());
    } else if (item.kind == PendingKind.video) {
      state = videoRefusalMessage(error);
    } else if (error == outsideTerritoryCode) {
      state = t.places.refused(territory: ref.watch(territoryProvider).label);
    } else {
      state = t.sync.item_error(message: error);
    }
    return QaId(
      SyncQueueKeys.item(item.id),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: sb.target),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_title, style: sb.text.label),
              Text(
                state,
                style: sb.text.bodySmall.copyWith(
                  color: error == null ? c.inkMuted : c.danger,
                ),
              ),
              if (fraction != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: LinearProgressIndicator(
                    value: fraction!.clamp(0.0, 1.0),
                    minHeight: 4,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
