import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'security_banner.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

final securityEventsProvider = FutureProvider.autoDispose<List<SecurityEvent>>(
  (ref) async {
    final events = await ref.read(apiClientProvider).securityEvents();
    return [...events]..sort((a, b) => b.at.compareTo(a.at));
  },
  retry: (_, _) => null,
);

String securityEventLabel(String kind, [String? role]) {
  final kinds = t.settings.journal.kinds;
  if (kind == 'role_changed' && role != null && role.isNotEmpty) {
    return kinds.role_changed_to(role: roleLabel(role));
  }
  return switch (kind) {
    'registered' => kinds.registered,
    'approved' => kinds.approved,
    'rejected' => kinds.rejected,
    'suspended' => kinds.suspended,
    'reactivated' => kinds.reactivated,
    'password_changed' => kinds.password_changed,
    'password_recovered' => kinds.password_recovered,
    'password_reset_by_admin' => kinds.password_reset_by_admin,
    'reset_code_issued' => kinds.reset_code_issued,
    'recovery_codes_regenerated' => kinds.recovery_codes_regenerated,
    'mfa_enabled' => kinds.mfa_enabled,
    'mfa_disabled' => kinds.mfa_disabled,
    'mfa_reset_by_admin' => kinds.mfa_reset_by_admin,
    'role_changed' => kinds.role_changed,
    'deletion_requested' => kinds.deletion_requested,
    'deletion_cancelled' => kinds.deletion_cancelled,
    'content_moderated' => kinds.content_moderated,
    'registration_resubmitted' => kinds.registration_resubmitted,
    _ => kind,
  };
}

String? securityEventReason(String? reason) {
  if (reason == null || reason.isEmpty) return null;
  final r = t.settings.journal.reasons;
  final label = switch (reason) {
    'inappropriate' => r.inappropriate,
    'harassment' => r.harassment,
    'personal_data' => r.personal_data,
    'false_data' => r.false_data,
    'spam' => r.spam,
    'other' => r.other,
    _ => reason,
  };
  return t.settings.journal.reason(reason: label);
}

IconData securityEventIcon(String kind) => switch (kind) {
  'mfa_enabled' || 'mfa_disabled' || 'mfa_reset_by_admin' => Icons.verified_user_outlined,
  'password_changed' ||
  'password_recovered' ||
  'password_reset_by_admin' ||
  'reset_code_issued' => Icons.key_rounded,
  'recovery_codes_regenerated' => Icons.pin_outlined,
  'suspended' || 'rejected' || 'content_moderated' => Icons.gpp_maybe_outlined,
  'role_changed' => Icons.badge_outlined,
  'deletion_requested' || 'deletion_cancelled' => Icons.person_remove_outlined,
  _ => Icons.shield_outlined,
};

class SecurityJournalScreen extends ConsumerWidget {
  const SecurityJournalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(securityEventsProvider);
    ref.listen(securityEventsProvider, (_, next) {
      final list = next.value;
      if (list != null) {
        ref.read(securityBannerProvider.notifier).acknowledge(list);
      }
    });
    return QaId(
      SettingsKeys.eventsScreen,
      child: SettingsPage(
        title: t.settings.journal.title,
        parent: '/settings/security',
        child: SecurityJournalBody(
          events: events,
          onRetry: () => ref.invalidate(securityEventsProvider),
        ),
      ),
    );
  }
}

class SecurityJournalBody extends StatelessWidget {
  const SecurityJournalBody({
    super.key,
    required this.events,
    required this.onRetry,
    this.skeletonDelay = const Duration(milliseconds: 300),
  });

  final AsyncValue<List<SecurityEvent>> events;
  final VoidCallback onRetry;
  final Duration skeletonDelay;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final j = t.settings.journal;
    return events.when(
      loading: () => SbSkeleton(
        kind: SbSkeletonKind.list,
        count: 5,
        appearAfter: skeletonDelay,
      ),
      error: (error, _) {
        final offline = error is ApiException && error.isNetwork;
        return SizedBox(
          height: offline ? 360 : null,
          child: offline
              ? SbEmptyState(
                  illustration: SbIllustrationKind.offline,
                  title: t.settings.offline_only,
                  message: t.settings.offline_only_hint,
                )
              : SbErrorState(
                  qaKey: SettingsKeys.eventsError,
                  title: j.error,
                  retryLabel: t.common.retry,
                  onRetry: onRetry,
                ),
        );
      },
      data: (list) {
        if (list.isEmpty) {
          return SizedBox(
            height: 360,
            child: SbEmptyState(
              qaKey: SettingsKeys.eventsEmpty,
              icon: Icons.history_rounded,
              title: j.empty,
              message: j.empty_hint,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                j.intro,
                style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
              ),
            ),
            SettingsGroup(
              children: [
                for (var i = 0; i < list.length; i++) _EventRow(index: i, event: list[i]),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.index, required this.event});

  final int index;
  final SecurityEvent event;

  @override
  Widget build(BuildContext context) {
    final label = securityEventLabel(event.kind, event.role);
    final mentionsAdmin = event.kind.endsWith('_by_admin') || event.kind == 'reset_code_issued';
    final reason = securityEventReason(event.reason);
    final lines = [
      SbFormat.dateTime(event.at.toLocal()),
      if (event.byAdmin && !mentionsAdmin) t.settings.journal.by_admin,
      ?reason,
    ];
    return SbListRow(
      qaKey: SettingsKeys.event(index),
      leading: Icon(securityEventIcon(event.kind)),
      title: label,
      subtitle: lines.join('\n'),
      semanticLabel: '$label, ${lines.join(', ')}',
    );
  }
}
