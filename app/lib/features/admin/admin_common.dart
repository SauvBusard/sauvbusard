import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'admin_keys.dart';

String adminErrorText(Object error) {
  final e = t.admin.error;
  if (error is! ApiException) return e.generic;
  if (error.isNetwork) return e.network;
  return switch (error.code) {
    'mfa_enrolment_required' => e.mfa,
    'forbidden' => e.self,
    'membership_card_missing' => e.card_missing,
    'validation' => e.invalid,
    'not_found' => e.not_found,
    _ => e.generic,
  };
}

bool needsMfa(Object? error) =>
    error is ApiException && error.code == 'mfa_enrolment_required';

class AdminPage extends ConsumerWidget {
  const AdminPage({
    super.key,
    required this.title,
    required this.qaKey,
    required this.child,
    this.parent = '/admin',
  });

  final String title;
  final String qaKey;
  final Widget child;
  final String parent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final locked = user != null && !user.mfaSession;
    return QaId(
      qaKey,
      child: SettingsPage(
        title: title,
        parent: parent,
        child: locked ? AdminMfaGate(user: user) : child,
      ),
    );
  }
}

class AdminMfaGate extends ConsumerWidget {
  const AdminMfaGate({super.key, required this.user});

  final Me user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = t.admin.gate;
    final sb = context.sb;
    final enrolled = user.totpEnabled;
    return QaId(
      AdminKeys.gate,
      child: SbCard(
        tone: SbTone.info,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(g.title, style: sb.text.title)),
            const SizedBox(height: 8),
            Text(enrolled ? g.enabled_body : g.off_body, style: sb.text.body),
            const SizedBox(height: 16),
            SbButton(
              qaKey: AdminKeys.gateAction,
              label: enrolled ? g.enabled_action : g.off_action,
              expanded: true,
              onPressed: () async {
                if (enrolled) {
                  await ref.read(sessionProvider.notifier).logout();
                } else {
                  await context.push('/settings/security');
                  await ref.read(sessionProvider.notifier).refreshMe();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class AdminErrorView extends ConsumerWidget {
  const AdminErrorView({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    if (needsMfa(error) && user != null) return AdminMfaGate(user: user);
    if (error is ApiException && (error as ApiException).isNetwork) {
      return SizedBox(
        height: 360,
        child: SbEmptyState(
          qaKey: AdminKeys.offline,
          illustration: SbIllustrationKind.offline,
          title: t.admin.offline.title,
          message: t.admin.offline.message,
          actionLabel: t.common.retry,
          actionQaKey: AdminKeys.errorRetry,
          onAction: onRetry,
        ),
      );
    }
    return SbErrorState(
      qaKey: AdminKeys.error,
      title: adminErrorText(error),
      retryLabel: t.common.retry,
      retryQaKey: AdminKeys.errorRetry,
      onRetry: onRetry,
    );
  }
}

String accountStatusLabel(AccountStatus status) => switch (status) {
  AccountStatus.pending => t.admin.status.pending,
  AccountStatus.active => t.admin.status.active,
  AccountStatus.rejected => t.admin.status.rejected,
  AccountStatus.suspended => t.admin.status.suspended,
};

SbTone accountStatusTone(AccountStatus status) => switch (status) {
  AccountStatus.pending => SbTone.warning,
  AccountStatus.active => SbTone.success,
  AccountStatus.rejected || AccountStatus.suspended => SbTone.danger,
};
