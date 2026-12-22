import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../auth/membership_card_flow.dart';
import '../auth/membership_card_sender.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

String membershipCardStatusText(MembershipCard card) {
  final s = t.settings.card;
  String date(DateTime? value) =>
      value == null ? '' : SbFormat.date(value.toLocal());
  return switch (card.state) {
    MembershipCardState.submitted => s.status_submitted(
      date: date(card.submittedAt),
    ),
    MembershipCardState.verified => s.status_verified(
      date: date(card.verifiedAt),
    ),
    MembershipCardState.requested => s.status_requested(
      reason: cardReasonLabel(card.resubmitReason),
    ),
    MembershipCardState.missing => s.status_missing,
    MembershipCardState.notRequired => s.status_not_required,
  };
}

bool membershipCardHasFile(MembershipCard card) => switch (card.state) {
  MembershipCardState.submitted || MembershipCardState.verified => true,
  MembershipCardState.requested =>
    card.submittedAt != null || card.verifiedAt != null,
  _ => false,
};

class MembershipCardScreen extends ConsumerWidget {
  const MembershipCardScreen({super.key, this.autoStart = false});

  final bool autoStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final card = user?.membershipCard ?? const MembershipCard.notRequired();
    final sb = context.sb;
    final s = t.settings.card;
    final hasFile = membershipCardHasFile(card);
    final confirmReplace = hasFile && user?.status == AccountStatus.active;
    return SettingsPage(
      title: s.title,
      child: QaId(
        SettingsKeys.cardScreen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QaId(
              SettingsKeys.cardStatus,
              child: Text(
                membershipCardStatusText(card),
                style: sb.text.title,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              s.caption,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
            const SizedBox(height: 24),
            if (hasFile) ...[
              SbButton(
                label: s.view,
                expanded: true,
                kind: SbButtonKind.tonal,
                leading: const Icon(Icons.visibility_outlined),
                onPressed: () => context.push('/settings/membership-card/view'),
                qaKey: SettingsKeys.cardView,
              ),
              const SizedBox(height: 12),
            ],
            if (card.isRequired)
              MembershipCardSender(
                keyPrefix: SettingsKeys.cardPrefix,
                buttonKey: SettingsKeys.cardReplace,
                label: hasFile ? s.replace : s.send,
                filled: !hasFile,
                autoStart: autoStart,
                confirm: confirmReplace ? _confirm : null,
              ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirm(BuildContext context) => showSbConfirm(
    context: context,
    title: t.settings.card.replace_title,
    message: t.settings.card.replace_message,
    confirmLabel: t.settings.card.replace_confirm,
    cancelLabel: t.common.cancel,
    confirmQaKey: SettingsKeys.cardReplaceConfirm,
    cancelQaKey: SettingsKeys.cardReplaceCancel,
  );
}

class MembershipCardViewerScreen extends ConsumerStatefulWidget {
  const MembershipCardViewerScreen({super.key});

  @override
  ConsumerState<MembershipCardViewerScreen> createState() =>
      _MembershipCardViewerScreenState();
}

class _MembershipCardViewerScreenState
    extends ConsumerState<MembershipCardViewerScreen> {
  MemoryImage? _image;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _image?.evict();
    _image = null;
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final bytes = await ref.read(apiClientProvider).getMyMembershipCard();
      if (!mounted) return;
      setState(() => _image = MemoryImage(bytes));
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(
        () => _error = e.isNetwork
            ? t.auth.card.errors.network
            : e.code == 'not_found'
            ? t.settings.card.viewer_not_found
            : t.settings.card.viewer_failed,
      );
    } on Object {
      if (mounted) setState(() => _error = t.settings.card.viewer_failed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final image = _image;
    final Widget body;
    if (_error != null) {
      body = Padding(
        padding: EdgeInsets.all(sb.margin),
        child: Center(
          child: QaId(
            SettingsKeys.cardViewerError,
            child: Text(_error!, textAlign: TextAlign.center, style: sb.text.body),
          ),
        ),
      );
    } else if (image == null) {
      body = Center(
        child: Semantics(
          label: t.settings.card.viewer_loading,
          child: const CircularProgressIndicator(),
        ),
      );
    } else {
      body = QaId(
        SettingsKeys.cardViewer,
        child: Semantics(
          label: t.settings.card.viewer_label,
          image: true,
          child: InteractiveViewer(
            minScale: 1,
            maxScale: 5,
            child: Center(
              child: Image(image: image, fit: BoxFit.contain, gaplessPlayback: true),
            ),
          ),
        ),
      );
    }
    return SettingsPage(
      title: t.settings.card.viewer_title,
      scrollable: false,
      parent: '/settings/membership-card',
      leadingQaKey: SettingsKeys.cardViewerClose,
      child: body,
    );
  }
}
