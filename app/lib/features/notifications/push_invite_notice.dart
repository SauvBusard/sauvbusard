import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/push/push_controller.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'notifications_keys.dart';

SbNotice? pushInviteNoticeFor(WidgetRef ref, {required bool onMap}) {
  if (!onMap || !ref.watch(pushControllerProvider.select((p) => p.invitable))) return null;
  final controller = ref.read(pushControllerProvider.notifier);
  return SbNotice(
    message: t.notifications.invite.message,
    kind: SbNoticeKind.info,
    icon: Icons.notifications_active_outlined,
    qaKey: NotificationsKeys.invite,
    action: SbNoticeAction(
      label: t.notifications.invite.enable,
      onTap: controller.enable,
      qaKey: NotificationsKeys.inviteEnable,
    ),
    onDismiss: controller.dismissInvite,
    dismissLabel: t.notifications.invite.dismiss,
    dismissQaKey: NotificationsKeys.inviteDismiss,
  );
}
