import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../auth/membership_card_flow.dart';
import 'settings_keys.dart';

class CardBannerDismissed extends Notifier<bool> {
  @override
  bool build() => false;

  void dismiss() => state = true;
}

final cardBannerDismissedProvider =
    NotifierProvider<CardBannerDismissed, bool>(CardBannerDismissed.new);

Widget? cardBannerFor(WidgetRef ref, BuildContext context) {
  final user = ref.watch(currentUserProvider);
  final dismissed = ref.watch(cardBannerDismissedProvider);
  if (dismissed || user == null || user.status != AccountStatus.active) {
    return null;
  }
  if (user.membershipCard.state != MembershipCardState.requested) return null;
  return MembershipCardBanner(
    reason: cardReasonLabel(user.membershipCard.resubmitReason),
    onSend: () => context.push('/settings/membership-card?replace=1'),
    onLater: ref.read(cardBannerDismissedProvider.notifier).dismiss,
  );
}

class MembershipCardBanner extends StatelessWidget {
  const MembershipCardBanner({
    super.key,
    required this.reason,
    required this.onSend,
    required this.onLater,
  });

  final String reason;
  final VoidCallback onSend;
  final VoidCallback onLater;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final colors = sbToneColors(sb, SbTone.info);
    return Semantics(
      liveRegion: true,
      container: true,
      child: QaId(
        SettingsKeys.cardBanner,
        child: Container(
          width: double.infinity,
          padding: EdgeInsets.fromLTRB(sb.margin, 8, sb.margin, 4),
          decoration: BoxDecoration(
            color: colors.bg,
            border: Border(
              bottom: BorderSide(
                color: sb.isSun ? sb.colors.lineStrong : sb.colors.line,
                width: sb.borderWidth,
              ),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(Icons.badge_outlined, size: 20, color: colors.accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      t.shell.card_banner(reason: reason),
                      style: sb.text.bodySmall.copyWith(color: colors.fg),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  SbButton(
                    label: t.shell.card_banner_send,
                    kind: SbButtonKind.text,
                    onPressed: onSend,
                    qaKey: SettingsKeys.cardBannerSend,
                  ),
                  SbButton(
                    label: t.shell.card_banner_later,
                    kind: SbButtonKind.text,
                    onPressed: onLater,
                    qaKey: SettingsKeys.cardBannerLater,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
