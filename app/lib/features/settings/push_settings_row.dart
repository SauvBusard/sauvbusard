import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/push/push_controller.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

String pushStatusText(PushStatus status) {
  final p = t.settings.push;
  return switch (status) {
    PushStatus.off => p.status_off,
    PushStatus.registering => p.status_registering,
    PushStatus.active => p.status_active,
    PushStatus.permissionDenied => p.status_permission_denied,
    PushStatus.unavailable => p.status_unavailable,
    PushStatus.limitReached => p.status_limit_reached,
    PushStatus.forbidden => p.status_forbidden,
    PushStatus.failed => p.status_failed,
  };
}

class PushSettingsRow extends ConsumerWidget {
  const PushSettingsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pushControllerProvider);
    final controller = ref.read(pushControllerProvider.notifier);
    final sb = context.sb;
    final c = sb.colors;
    final p = t.settings.push;
    final status = state.status;
    final problem = state.enabled &&
        status != PushStatus.active &&
        status != PushStatus.registering;
    final canRetry = state.enabled &&
        const {PushStatus.limitReached, PushStatus.failed}.contains(status);
    return QaId(
      SettingsKeys.push,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbListRow(
            qaKey: SettingsKeys.pushToggle,
            leading: const Icon(Icons.notifications_active_outlined),
            title: p.title,
            subtitle: p.hint,
            switchValue: state.enabled,
            onSwitch: (on) => on ? controller.enable() : controller.disable(),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(sb.margin + sb.iconSize + 14, 0, sb.margin, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                QaId(
                  SettingsKeys.pushStatus,
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      pushStatusText(status),
                      style: sb.text.bodySmall.copyWith(
                        color: problem ? c.danger : c.inkMuted,
                        fontWeight: problem ? FontWeight.w600 : null,
                      ),
                    ),
                  ),
                ),
                if (state.enabled && status == PushStatus.permissionDenied) ...[
                  const SizedBox(height: 8),
                  SbButton(
                    qaKey: SettingsKeys.pushOpenSettings,
                    label: p.open_settings,
                    kind: SbButtonKind.tonal,
                    leading: const Icon(Icons.settings_outlined),
                    onPressed: controller.openSystemSettings,
                  ),
                ],
                if (canRetry) ...[
                  const SizedBox(height: 8),
                  SbButton(
                    qaKey: SettingsKeys.pushRetry,
                    label: p.retry,
                    kind: SbButtonKind.tonal,
                    leading: const Icon(Icons.refresh_rounded),
                    onPressed: controller.retry,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
