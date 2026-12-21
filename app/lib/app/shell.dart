import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api/models.dart';
import '../core/auth/session.dart';
import '../core/device/providers.dart';
import '../core/sync/sync_engine.dart';
import '../core/ui/ui.dart';
import '../features/capture/capture_keys.dart';
import '../features/settings/security_banner.dart';
import '../i18n/strings.g.dart';

abstract final class ShellKeys {
  static const navMap = 'shell.nav.map';
  static const navMine = 'shell.nav.mine';
  static const navNests = 'shell.nav.nests';
  static const navStats = 'shell.nav.stats';
  static const navSettings = 'shell.nav.settings';
  static const navHome = 'pending.screen';
  static const offlineBanner = 'shell.offline_banner';
  static const syncBadge = 'shell.sync_badge';
  static const syncNow = 'shell.sync_now';
  static const syncStatus = 'sync.status';
  static const adminPendingBanner = 'shell.admin_pending_banner';
  static const adminReportsBanner = 'admin.reports_banner';
  static const adminBannerDismiss = 'shell.admin_banner.dismiss';
}

const _tabPaths = ['/map', '/mine', '/nests', '/stats'];

int? tabIndexFor(String location) {
  if (location.startsWith('/observations') || location.startsWith('/join')) {
    return 1;
  }
  for (var i = 0; i < _tabPaths.length; i++) {
    if (location.startsWith(_tabPaths[i])) return i;
  }
  return null;
}

class AppShell extends ConsumerStatefulWidget {
  const AppShell({
    super.key,
    required this.location,
    required this.child,
    this.pendingAccount = false,
  });

  final String location;
  final Widget child;
  final bool pendingAccount;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  Timer? _collapse;
  bool _offlineCollapsed = false;
  bool _adminDismissed = false;

  bool get _onMap => widget.location == '/map';

  @override
  void dispose() {
    _collapse?.cancel();
    super.dispose();
  }

  void _trackOffline(bool offline) {
    if (!offline || !_onMap) {
      _collapse?.cancel();
      _collapse = null;
      if (_offlineCollapsed) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) setState(() => _offlineCollapsed = false);
        });
      }
      return;
    }
    if (_offlineCollapsed || _collapse != null) return;
    _collapse = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _offlineCollapsed = true);
    });
  }

  List<SbNavItem> _items(bool pending) => pending
      ? [
          SbNavItem(
            label: t.shell.nav.home,
            icon: Icons.home_outlined,
            selectedIcon: Icons.home_rounded,
            qaKey: ShellKeys.navHome,
          ),
          SbNavItem(
            label: t.shell.nav.mine,
            icon: Icons.list_alt_rounded,
            qaKey: ShellKeys.navMine,
          ),
        ]
      : [
          SbNavItem(
            label: t.shell.nav.map,
            icon: Icons.map_outlined,
            selectedIcon: Icons.map_rounded,
            qaKey: ShellKeys.navMap,
          ),
          SbNavItem(
            label: t.shell.nav.mine,
            icon: Icons.list_alt_rounded,
            qaKey: ShellKeys.navMine,
          ),
          SbNavItem(
            label: t.shell.nav.nests,
            icon: Icons.egg_outlined,
            selectedIcon: Icons.egg_rounded,
            qaKey: ShellKeys.navNests,
          ),
          SbNavItem(
            label: t.shell.nav.stats,
            icon: Icons.bar_chart_rounded,
            qaKey: ShellKeys.navStats,
          ),
        ];

  SbNotice? _adminNotice(Me? user) {
    if (_adminDismissed || !_onMap || user == null || !user.isAdmin) return null;
    final approvals = user.pendingApprovals ?? 0;
    final reports = user.openReports ?? 0;
    if (approvals == 0 && reports == 0) return null;
    final origin = ref.read(appConfigProvider).origin;
    void open(String path) =>
        ref.read(externalNavigatorProvider).open(Uri.parse('$origin$path'));
    return SbNotice(
      message: '',
      kind: SbNoticeKind.warning,
      icon: Icons.admin_panel_settings_outlined,
      onDismiss: () => setState(() => _adminDismissed = true),
      dismissLabel: t.shell.admin_dismiss,
      dismissQaKey: ShellKeys.adminBannerDismiss,
      segments: [
        if (approvals > 0)
          SbNoticeAction(
            label: approvals == 1 ? t.shell.admin_pending_one : t.shell.admin_pending_many(count: approvals),
            onTap: () => open('/admin/validations'),
            qaKey: ShellKeys.adminPendingBanner,
          ),
        if (reports > 0)
          SbNoticeAction(
            label: reports == 1 ? t.shell.admin_reports_one : t.shell.admin_reports_many(count: reports),
            onTap: () => open('/admin/signalements'),
            qaKey: ShellKeys.adminReportsBanner,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(onlineProvider).value ?? true;
    final pending = ref.watch(syncStatusProvider).value ?? 0;
    final phase = ref.watch(syncPhaseProvider);
    final user = ref.watch(currentUserProvider);
    _trackOffline(!online);

    final failed = phase == SyncPhase.failed;
    final syncState = failed
        ? SbSyncState.failed
        : phase == SyncPhase.syncing
        ? SbSyncState.sending
        : !online
        ? SbSyncState.offline
        : pending > 0
        ? SbSyncState.pending
        : SbSyncState.upToDate;
    final collapsedOffline = !online && _offlineCollapsed && _onMap && !failed;
    final label = switch (syncState) {
      SbSyncState.upToDate => t.ui.sync.up_to_date,
      SbSyncState.pending => t.ui.sync.pending,
      SbSyncState.sending => t.ui.sync.sending,
      SbSyncState.offline => t.ui.sync.offline,
      SbSyncState.failed => t.ui.sync.failed,
    };
    final semantic = collapsedOffline || syncState == SbSyncState.offline
        ? t.ui.notice.offline_chip
        : pending > 0
        ? '$label, ${t.ui.sync.pending_count(count: pending)}'
        : label;

    final chip = SbSyncChip(
      state: syncState,
      label: label,
      count: pending,
      semanticLabel: semantic,
      onTap: () => ref.read(syncEngineProvider).syncNow(),
      qaKey: ShellKeys.syncNow,
      labelQaKey: collapsedOffline ? ShellKeys.offlineBanner : ShellKeys.syncStatus,
      badgeQaKey: ShellKeys.syncBadge,
    );

    final notice = failed
        ? SbNotice(
            message: t.sync.failed,
            kind: SbNoticeKind.error,
            qaKey: ShellKeys.syncStatus,
            action: SbNoticeAction(
              label: t.common.retry,
              onTap: () => ref.read(syncEngineProvider).syncNow(),
            ),
          )
        : (!online && !collapsedOffline)
        ? SbNotice(
            message: t.shell.offline_banner,
            kind: SbNoticeKind.info,
            qaKey: ShellKeys.offlineBanner,
          )
        : null;

    final selected = tabIndexFor(widget.location);
    final pendingAccount = widget.pendingAccount || (user?.isPending ?? false);
    final items = _items(pendingAccount);
    final paths = pendingAccount ? const ['/pending', '/mine'] : _tabPaths;

    return Scaffold(
      body: Column(
        children: [
          SbAppBar(
            title: t.shell.app_name,
            actions: [
              chip,
              const SizedBox(width: 4),
              SbAvatarButton(
                name: user?.pseudonym,
                semanticLabel: t.shell.avatar_label,
                onTap: () => context.go('/settings'),
                qaKey: ShellKeys.navSettings,
                selected:
                    widget.location.startsWith('/settings') || widget.location.startsWith('/about'),
              ),
            ],
          ),
          SbNoticeStack(
            notices: [securityNoticeFor(ref, context), notice, _adminNotice(user)],
          ),
          Expanded(child: widget.child),
        ],
      ),
      bottomNavigationBar: SbNavBar(
        leading: pendingAccount ? items : items.sublist(0, 2),
        trailing: pendingAccount ? const [] : items.sublist(2),
        selectedIndex: pendingAccount ? (selected == 1 ? 1 : 0) : selected,
        onSelected: (i) => context.go(paths[i]),
        capture: SbCaptureButton(
          label: t.shell.observe,
          qaKey: CaptureKeys.fab,
          onPressed: () => context.push('/capture'),
          onLongPress: () => context.push('/capture?repeat=1'),
        ),
      ),
    );
  }
}
