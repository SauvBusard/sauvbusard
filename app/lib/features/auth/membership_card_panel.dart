import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_keys.dart';
import 'membership_card_flow.dart';
import 'membership_card_sender.dart';

String membershipCardStateText(MembershipCard card) {
  final c = t.auth.card;
  return switch (card.state) {
    MembershipCardState.missing => c.state_missing,
    MembershipCardState.requested => c.state_requested(
      reason: cardReasonLabel(card.resubmitReason),
    ),
    MembershipCardState.submitted =>
      card.submittedAt == null
          ? c.sent
          : c.state_submitted(date: SbFormat.date(card.submittedAt!.toLocal())),
    MembershipCardState.verified => c.state_verified,
    MembershipCardState.notRequired => '',
  };
}

String membershipCardActionLabel(MembershipCard card) => switch (card.state) {
  MembershipCardState.missing => t.auth.card.send_missing,
  MembershipCardState.requested => t.auth.card.send_requested,
  _ => t.auth.card.replace,
};

class PendingCardBlock extends ConsumerWidget {
  const PendingCardBlock({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final card = ref.watch(
      currentUserProvider.select((u) => u?.membershipCard),
    );
    if (card == null || !card.isRequired) return const SizedBox.shrink();
    final needsCard =
        card.state == MembershipCardState.missing ||
        card.state == MembershipCardState.requested;
    return CardBlockView(
      card: card,
      sender: MembershipCardSender(
        keyPrefix: 'pending.card',
        buttonKey: AuthKeys.pendingCardSend,
        label: membershipCardActionLabel(card),
        filled: needsCard,
      ),
    );
  }
}

class CardBlockView extends StatelessWidget {
  const CardBlockView({super.key, required this.card, required this.sender});

  final MembershipCard card;
  final Widget sender;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final needsCard =
        card.state == MembershipCardState.missing ||
        card.state == MembershipCardState.requested;
    final accent = needsCard ? c.warning : c.primary;
    return ClipRRect(
      borderRadius: BorderRadius.circular(SbRadius.m),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.surfaceRaised,
          border: Border.all(color: c.line, width: sb.borderWidth),
          borderRadius: BorderRadius.circular(SbRadius.m),
        ),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 4, color: accent),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(t.auth.card.title, style: sb.text.titleSmall),
                      ),
                      const SizedBox(height: 8),
                      QaId(
                        AuthKeys.pendingCardStatus,
                        child: Text(
                          membershipCardStateText(card),
                          style: sb.text.bodySmall,
                        ),
                      ),
                      const SizedBox(height: 12),
                      sender,
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
