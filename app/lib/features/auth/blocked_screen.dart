import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';

class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final blocked = session is SessionBlocked ? session : null;
    return BlockedView(
      status: blocked?.status ?? AccountStatus.rejected,
      reason: blocked?.reason,
      onLogout: () => ref.read(sessionProvider.notifier).leaveBlocked(),
    );
  }
}

class BlockedView extends StatelessWidget {
  const BlockedView({
    super.key,
    required this.status,
    required this.onLogout,
    this.reason,
  });

  final AccountStatus status;
  final String? reason;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final suspended = status == AccountStatus.suspended;
    final label = suspended
        ? t.auth.blocked.message_suspended
        : t.auth.blocked.message_rejected;
    final hasReason = reason != null && reason!.isNotEmpty;
    return QaId(
      AuthKeys.blockedScreen,
      child: AuthLayout(
        headline: suspended
            ? t.auth.blocked.title_suspended
            : t.auth.blocked.title_rejected,
        intro: suspended
            ? t.auth.blocked.body_suspended
            : t.auth.blocked.body_rejected,
        primary: SbButton(
          label: t.auth.blocked.logout,
          expanded: true,
          onPressed: onLogout,
          qaKey: AuthKeys.blockedLogout,
        ),
        children: [
          AuthErrorBox(message: hasReason ? '$label : $reason' : label),
          const SizedBox(height: 16),
          Text(
            t.auth.blocked.contact,
            style: sb.text.body.copyWith(color: sb.colors.inkMuted),
          ),
        ],
      ),
    );
  }
}
