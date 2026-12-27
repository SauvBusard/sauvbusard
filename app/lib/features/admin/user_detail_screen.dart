import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../auth/membership_card_flow.dart';
import '../settings/settings_page.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_models.dart';
import 'admin_repository.dart';
import 'reason_sheet.dart';
import 'role_control.dart';

String adminCardLine(AdminCard admin) {
  final u = t.admin.user;
  String date(DateTime? v) => v == null ? '' : SbFormat.date(v.toLocal());
  final card = admin.card;
  final who = admin.verifiedByPseudonym ?? u.card_unknown_admin;
  return switch (card.state) {
    MembershipCardState.verified => u.card_verified(date: date(card.verifiedAt), admin: who),
    MembershipCardState.submitted =>
      card.verifiedAt != null
          ? u.card_submitted_previous(
              date: date(card.submittedAt),
              previous: date(card.verifiedAt),
              admin: who,
            )
          : u.card_submitted(date: date(card.submittedAt)),
    MembershipCardState.requested => u.card_requested(
      date: date(card.requestedAt),
      reason: cardReasonLabel(card.resubmitReason),
    ),
    MembershipCardState.missing => u.card_missing,
    MembershipCardState.notRequired => u.card_not_required,
  };
}

class AdminUserScreen extends ConsumerStatefulWidget {
  const AdminUserScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<AdminUserScreen> createState() => _AdminUserScreenState();
}

class _AdminUserScreenState extends ConsumerState<AdminUserScreen> {
  AdminUser? _user;
  Object? _loadError;
  Object? _actionError;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final user = await ref.read(adminRepositoryProvider).user(widget.id);
      if (mounted) setState(() => _user = user);
    } on Object catch (e) {
      if (mounted) setState(() => _loadError = e);
    }
  }

  Future<void> _run(Future<AdminUser> Function() work, String done) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _actionError = null;
    });
    try {
      final next = await work();
      if (!mounted) return;
      setState(() {
        _user = next;
        _busy = false;
      });
      SbToast.show(context, message: done, qaKey: AdminKeys.userToast);
      ref.read(adminRevisionProvider.notifier).bump();
      await ref.read(sessionProvider.notifier).refreshMe();
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _actionError = e;
      });
    }
  }

  Future<void> _decide(String status, String done) =>
      _run(() => ref.read(adminRepositoryProvider).setStatus(widget.id, status), done);

  Future<void> _decideWithReason({
    required AdminUser user,
    required String status,
    required String done,
    required String title,
    required String body,
    required String confirm,
    bool mandatory = false,
  }) async {
    final reason = await showReasonSheet(
      context,
      title: title,
      body: body,
      confirmLabel: confirm,
      mandatory: mandatory,
    );
    if (reason == null || !mounted) return;
    await _run(
      () => ref.read(adminRepositoryProvider).setStatus(widget.id, status, reason: reason),
      done,
    );
  }

  Future<void> _refreshRole() async {
    try {
      final user = await ref.read(adminRepositoryProvider).user(widget.id);
      if (!mounted) return;
      setState(() => _user = user);
      SbToast.show(context, message: t.admin.role.saved, qaKey: AdminKeys.userToast);
    } on Object catch (e) {
      if (mounted) setState(() => _actionError = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    final error = _loadError;
    final Widget body;
    if (user != null) {
      body = _Fiche(
        user: user,
        busy: _busy,
        error: _actionError,
        selfId: ref.watch(currentUserProvider)?.id,
        cardRequired: ref.watch(referenceProvider).value?.membershipCard.required ?? false,
        onApprove: (role) => _run(
          () => ref.read(adminRepositoryProvider).setStatus(widget.id, 'active', role: role),
          t.admin.user.approved_toast,
        ),
        onReactivate: () => _decide('active', t.admin.user.reactivated_toast),
        onVerify: () => _run(
          () => ref.read(adminRepositoryProvider).verifyCard(widget.id),
          t.admin.user.card_verified_toast,
        ),
        onReject: () {
          final r = t.admin.reason;
          _decideWithReason(
            user: user,
            status: 'rejected',
            done: t.admin.user.rejected_toast,
            title: r.reject_title(pseudonym: user.pseudonym),
            body: r.reject_body(pseudonym: user.pseudonym),
            confirm: r.reject_confirm,
            mandatory: true,
          );
        },
        onSuspend: () {
          final r = t.admin.reason;
          _decideWithReason(
            user: user,
            status: 'suspended',
            done: t.admin.user.suspended_toast,
            title: r.suspend_title(pseudonym: user.pseudonym),
            body: r.suspend_body(pseudonym: user.pseudonym),
            confirm: r.suspend_confirm,
          );
        },
        onRoleSaved: _refreshRole,
      );
    } else if (error != null) {
      body = AdminErrorView(error: error, onRetry: _load);
    } else {
      body = const SbSkeleton(kind: SbSkeletonKind.list, count: 4);
    }
    return AdminPage(
      title: user?.pseudonym ?? t.admin.user.title,
      qaKey: AdminKeys.userScreen,
      parent: '/admin/users',
      child: body,
    );
  }
}

class _Fiche extends StatelessWidget {
  const _Fiche({
    required this.user,
    required this.busy,
    required this.error,
    required this.selfId,
    required this.cardRequired,
    required this.onApprove,
    required this.onReactivate,
    required this.onVerify,
    required this.onReject,
    required this.onSuspend,
    required this.onRoleSaved,
  });

  final AdminUser user;
  final bool busy;
  final Object? error;
  final String? selfId;
  final bool cardRequired;
  final ValueChanged<String> onApprove;
  final VoidCallback onReactivate;
  final VoidCallback onVerify;
  final VoidCallback onReject;
  final VoidCallback onSuspend;
  final VoidCallback onRoleSaved;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final u = t.admin.user;
    final self = selfId == user.id;
    final blocked = approvalBlocked(user, cardRequired: cardRequired);
    final note = user.registrationNote;
    final reason = user.statusReason;
    final seen = user.lastSeenAt;
    final created = user.createdAt;
    String date(DateTime v) => SbFormat.date(v.toLocal());
    final muted = sb.text.bodySmall.copyWith(color: sb.colors.inkMuted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (user.displayName != null && user.displayName!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(user.displayName!, style: sb.text.body),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 24),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SbStatusPill(
                qaKey: AdminKeys.userStatus,
                label: accountStatusLabel(user.status),
                tone: accountStatusTone(user.status),
              ),
              Text(roleLabel(user.role), style: sb.text.label),
              if (reason != null && reason.isNotEmpty) Text(u.reason(reason: reason), style: muted),
              if (user.resubmittedAt != null)
                QaId(
                  AdminKeys.userResubmitted,
                  child: Text(u.resubmitted(date: date(user.resubmittedAt!)), style: muted),
                ),
            ],
          ),
        ),
        _IdentityBlock(user: user),
        if (note != null && note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: QaId(
              AdminKeys.userNote,
              child: SbCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.note, style: sb.text.label),
                    const SizedBox(height: 4),
                    Text(note, style: sb.text.body),
                  ],
                ),
              ),
            ),
          ),
        SettingsGroup(
          title: u.card,
          children: [
            _FullWidth(
              padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 12),
              child: QaId(
                AdminKeys.userCard,
                child: Text(adminCardLine(user.card), style: sb.text.body),
              ),
            ),
            if (user.card.fileStored)
              SbListRow(
                qaKey: AdminKeys.userCardView,
                leading: const Icon(Icons.badge_outlined),
                title: u.card_view,
                chevron: true,
                onTap: () => context.push('/admin/users/${user.id}/card'),
              ),
            if (!self && user.status == AccountStatus.active && user.card.state == MembershipCardState.submitted)
              _FullWidth(
                padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 12),
                child: SbButton(
                  qaKey: AdminKeys.userCardVerify,
                  label: u.card_verify,
                  kind: SbButtonKind.tonal,
                  expanded: true,
                  onPressed: busy ? null : onVerify,
                ),
              ),
          ],
        ),
        if (!self && user.status != AccountStatus.pending && user.status != AccountStatus.rejected)
          SettingsGroup(
            title: t.admin.role.title,
            children: [
              _FullWidth(
                padding: EdgeInsets.all(sb.margin),
                child: AdminRoleControl(user: user, onSaved: onRoleSaved),
              ),
            ],
          ),
        SettingsGroup(
          title: u.activity,
          children: [
            _FullWidth(
              padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (created != null) Text(u.registered(date: date(created)), style: sb.text.body),
                  if (seen != null) Text(u.last_seen(date: date(seen)), style: sb.text.body),
                  Text(u.observations(count: user.observationCount), style: sb.text.body),
                  Text(u.nests(count: user.nestCount), style: sb.text.body),
                  Text(user.totpEnabled ? u.mfa_on : u.mfa_off, style: sb.text.body),
                ],
              ),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InlineError(message: adminErrorText(error!), qaKey: AdminKeys.userError),
          ),
        if (self)
          Text(u.self, style: muted)
        else
          _Actions(
            user: user,
            busy: busy,
            blocked: blocked,
            onApprove: onApprove,
            onReactivate: onReactivate,
            onReject: onReject,
            onSuspend: onSuspend,
          ),
      ],
    );
  }
}

class _IdentityBlock extends StatelessWidget {
  const _IdentityBlock({required this.user});

  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final u = t.admin.user;
    Widget line(String key, String label, String? value) => QaId(
      key,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          '$label : ${value == null || value.isEmpty ? u.identity_missing : value}',
          style: sb.text.body,
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: QaId(
        AdminKeys.userIdentity,
        child: SbCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(u.identity, style: sb.text.label),
              const SizedBox(height: 4),
              line(AdminKeys.userFirstName, u.first_name, user.firstName),
              line(AdminKeys.userLastName, u.last_name, user.lastName),
              line(AdminKeys.userEmail, u.email, user.email),
            ],
          ),
        ),
      ),
    );
  }
}

class _Actions extends StatefulWidget {
  const _Actions({
    required this.user,
    required this.busy,
    required this.blocked,
    required this.onApprove,
    required this.onReactivate,
    required this.onReject,
    required this.onSuspend,
  });

  final AdminUser user;
  final bool busy;
  final bool blocked;
  final ValueChanged<String> onApprove;
  final VoidCallback onReactivate;
  final VoidCallback onReject;
  final VoidCallback onSuspend;

  @override
  State<_Actions> createState() => _ActionsState();
}

class _ActionsState extends State<_Actions> {
  String _approveRole = 'observer';

  @override
  Widget build(BuildContext context) {
    final u = t.admin.user;
    final sb = context.sb;
    final _Actions(:user, :busy, :blocked, :onReactivate, :onReject, :onSuspend) = widget;
    Widget approve() => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(u.approve_grade, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
        const SizedBox(height: 4),
        SbSegmented<String>(
          groupLabel: u.approve_grade,
          value: _approveRole,
          perRow: 1,
          qaKey: AdminKeys.userApproveGrade,
          optionQaKey: (c) => AdminKeys.approveGradeOption(c.value),
          onChanged: busy ? (_) {} : (v) => setState(() => _approveRole = v),
          choices: [for (final code in adminRoleCodes) SbChoice(value: code, label: roleLabel(code))],
        ),
        const SizedBox(height: 4),
        Text(roleDescription(_approveRole), style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
        const SizedBox(height: 12),
        SbButton(
          qaKey: AdminKeys.userApprove,
          label: u.approve,
          expanded: true,
          loading: busy,
          onPressed: blocked ? null : () => widget.onApprove(_approveRole),
        ),
      ],
    );
    final children = switch (user.status) {
      AccountStatus.pending => [
        approve(),
        SbButton(
          qaKey: AdminKeys.userReject,
          label: u.reject,
          kind: SbButtonKind.dangerOutline,
          expanded: true,
          onPressed: busy ? null : onReject,
        ),
      ],
      AccountStatus.rejected => [approve()],
      AccountStatus.active => [
        SbButton(
          qaKey: AdminKeys.userSuspend,
          label: u.suspend,
          kind: SbButtonKind.dangerOutline,
          expanded: true,
          onPressed: busy ? null : onSuspend,
        ),
      ],
      AccountStatus.suspended => [
        SbButton(
          qaKey: AdminKeys.userReactivate,
          label: u.reactivate,
          expanded: true,
          loading: busy,
          onPressed: onReactivate,
        ),
      ],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(u.actions, style: sb.text.label)),
        const SizedBox(height: 8),
        if (blocked)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: QaId(
              AdminKeys.userApproveBlocked,
              child: Text(u.approve_blocked, style: sb.text.bodySmall.copyWith(color: sb.colors.danger)),
            ),
          ),
        for (final c in children) ...[c, const SizedBox(height: 8)],
      ],
    );
  }
}

class _FullWidth extends StatelessWidget {
  const _FullWidth({required this.padding, required this.child});

  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: double.infinity, child: Padding(padding: padding, child: child));
}
