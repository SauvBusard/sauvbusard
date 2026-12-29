import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import '../device/providers.dart';
import '../sync/sync_engine.dart';
import 'sync_queue_sheet.dart';
import 'ui.dart';

abstract final class SyncChipKeys {
  static const syncNow = 'shell.sync_now';
  static const syncStatus = 'sync.status';
  static const syncBadge = 'shell.sync_badge';
  static const offlineBanner = 'shell.offline_banner';
}

class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({super.key, this.collapsedOffline = false});

  final bool collapsedOffline;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final online = ref.watch(onlineProvider).value ?? true;
    final pending = ref.watch(syncStatusProvider).value ?? 0;
    final refused = ref.watch(syncRefusedProvider).value ?? 0;
    final phase = ref.watch(syncPhaseProvider);
    final toFix = refused > 0 && !(collapsedOffline && !online);
    final state = phase == SyncPhase.failed
        ? SbSyncState.failed
        : phase == SyncPhase.syncing
        ? SbSyncState.sending
        : toFix
        ? SbSyncState.failed
        : !online
        ? SbSyncState.offline
        : pending > 0
        ? SbSyncState.pending
        : SbSyncState.upToDate;
    final label = switch (state) {
      SbSyncState.upToDate => t.ui.sync.up_to_date,
      SbSyncState.pending => t.ui.sync.pending,
      SbSyncState.sending => t.ui.sync.sending,
      SbSyncState.offline => t.ui.sync.offline,
      SbSyncState.failed =>
        phase == SyncPhase.failed
            ? t.ui.sync.failed_short
            : t.ui.sync.to_fix(n: refused),
    };
    final semantic = state == SbSyncState.offline
        ? t.ui.notice.offline_chip
        : state == SbSyncState.failed && phase == SyncPhase.failed
        ? t.ui.sync.failed
        : pending > 0
        ? '$label, ${t.ui.sync.pending_count(count: pending)}'
        : label;
    return SbSyncChip(
      state: state,
      label: label,
      count: state == SbSyncState.failed && phase != SyncPhase.failed
          ? 0
          : pending,
      semanticLabel: semantic,
      onTap: () {
        ref.read(syncEngineProvider).syncNow();
        if (state == SbSyncState.failed || pending > 0 || refused > 0) {
          showSyncQueueSheet(context);
        }
      },
      qaKey: SyncChipKeys.syncNow,
      labelQaKey: collapsedOffline
          ? SyncChipKeys.offlineBanner
          : phase == SyncPhase.failed
          ? null
          : SyncChipKeys.syncStatus,
      badgeQaKey: SyncChipKeys.syncBadge,
    );
  }
}
