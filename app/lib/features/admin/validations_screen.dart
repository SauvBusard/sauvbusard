import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_user_list.dart';

class ValidationsScreen extends ConsumerStatefulWidget {
  const ValidationsScreen({super.key});

  @override
  ConsumerState<ValidationsScreen> createState() => _ValidationsScreenState();
}

class _ValidationsScreenState extends ConsumerState<ValidationsScreen> {
  int? _count;
  bool _more = false;

  @override
  Widget build(BuildContext context) {
    final v = t.admin.validations_screen;
    final sb = context.sb;
    final count = _count;
    final countText = count == null
        ? null
        : count == 0
        ? v.count_zero
        : count == 1
        ? v.count_one
        : v.count_many(count: _more ? '$count+' : '$count');
    return AdminPage(
      title: v.title,
      qaKey: AdminKeys.validationsScreen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(v.intro, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
          ),
          if (countText != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: QaId(
                AdminKeys.validationsCount,
                child: Text(countText, style: sb.text.label),
              ),
            ),
          AdminUserList(
            status: 'pending',
            limit: 200,
            rowKey: AdminKeys.validationRow,
            moreKey: AdminKeys.validationsMore,
            moreLabel: v.more,
            subtitle: (u) => [
              ?u.identityLine,
              '${v.waiting(days: u.waitingDays(ref.read(clockProvider).now()))} · ${_cardPill(u.card.state)}',
              if (u.resubmittedAt != null) v.resubmitted,
            ].join('\n'),
            trailing: (_) => null,
            onLoaded: (n, more) => setState(() {
              _count = n;
              _more = more;
            }),
            empty: SizedBox(
              height: 360,
              child: SbEmptyState(
                qaKey: AdminKeys.validationsEmpty,
                icon: Icons.how_to_reg_outlined,
                title: v.empty,
                message: v.empty_hint,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _cardPill(MembershipCardState state) => switch (state) {
  MembershipCardState.submitted => t.admin.card_pill.submitted,
  MembershipCardState.verified => t.admin.card_pill.verified,
  MembershipCardState.missing => t.admin.card_pill.missing,
  MembershipCardState.requested => t.admin.card_pill.requested,
  MembershipCardState.notRequired => t.admin.card_pill.not_required,
};
