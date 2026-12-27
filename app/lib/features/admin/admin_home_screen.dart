import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../notifications/notifications_keys.dart';
import '../settings/settings_page.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_repository.dart';

class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  int? _pending;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    unawaited(ref.read(sessionProvider.notifier).refreshMe());
    try {
      final count = await ref.read(adminRepositoryProvider).pendingCount();
      if (mounted) setState(() => _pending = count);
    } on Object {
      if (mounted) setState(() => _pending = null);
    }
  }

  Future<void> _open(String path) async {
    await context.push(path);
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(adminRevisionProvider, (_, _) => _load());
    final a = t.admin;
    final sb = context.sb;
    final user = ref.watch(currentUserProvider);
    final pending = user?.pendingApprovals ?? _pending;
    final reports = user?.openReports ?? 0;
    final locked = user != null && !user.mfaSession;
    return QaId(
      AdminKeys.homeScreen,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: SbSizing.maxContentWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (locked)
                  AdminMfaGate(user: user)
                else ...[
                  SettingsGroup(
                    title: a.section_queue,
                    children: [
                      SbListRow(
                        qaKey: AdminKeys.homeValidations,
                        leading: const Icon(Icons.how_to_reg_outlined),
                        title: a.validations,
                        subtitle: a.validations_hint,
                        trailing: pending == null || pending == 0
                            ? null
                            : QaId(
                                AdminKeys.homeValidationsCount,
                                child: SbStatusPill(label: '$pending', tone: SbTone.warning),
                              ),
                        chevron: true,
                        onTap: () => _open('/admin/validations'),
                      ),
                      SbListRow(
                        qaKey: AdminKeys.homeReports,
                        leading: const Icon(Icons.flag_outlined),
                        title: a.reports,
                        subtitle: reports == 0
                            ? a.reports_hint
                            : reports == 1
                            ? a.reports_count_one
                            : a.reports_count_many(count: reports),
                        trailing: reports == 0
                            ? null
                            : QaId(
                                AdminKeys.homeReportsCount,
                                child: SbStatusPill(label: '$reports', tone: SbTone.warning),
                              ),
                        chevron: true,
                        onTap: () => _open('/admin/reports'),
                      ),
                    ],
                  ),
                  SettingsGroup(
                    title: a.section_manage,
                    children: [
                      SbListRow(
                        qaKey: AdminKeys.homeUsers,
                        leading: const Icon(Icons.groups_outlined),
                        title: a.users,
                        subtitle: a.users_hint,
                        chevron: true,
                        onTap: () => _open('/admin/users'),
                      ),
                      SbListRow(
                        qaKey: NotificationsKeys.adminEntry,
                        leading: const Icon(Icons.campaign_outlined),
                        title: a.messages.entry,
                        subtitle: a.messages.entry_hint,
                        chevron: true,
                        onTap: () => _open('/admin/messages'),
                      ),
                    ],
                  ),
                ],
                SettingsGroup(
                  title: a.section_consult,
                  children: [
                    SbListRow(
                      qaKey: AdminKeys.homeStats,
                      leading: const Icon(Icons.bar_chart_rounded),
                      title: a.stats,
                      subtitle: a.stats_hint,
                      chevron: true,
                      onTap: () => context.push('/stats'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
