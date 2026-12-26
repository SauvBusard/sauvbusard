import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api/models.dart';
import '../core/auth/session.dart';
import '../core/brand/partner_logo.dart';
import '../core/device/providers.dart';
import '../core/sync/sync_engine.dart';
import '../core/update/in_app_updater.dart';
import '../core/ui/offline_strip.dart';
import '../core/ui/sync_status_chip.dart';
import '../core/ui/ui.dart';
import '../features/capture/capture_keys.dart';
import '../features/notifications/push_invite_notice.dart';
import '../features/onboarding/first_steps.dart';
import '../features/settings/membership_card_banner.dart';
import '../features/settings/security_banner.dart';
import '../i18n/strings.g.dart';

abstract final class ShellKeys {
  static const navMap = 'shell.nav.map';
  static const navMine = 'shell.nav.mine';
  static const navNests = 'shell.nav.nests';
  static const navStats = 'shell.nav.stats';
  static const navAdmin = 'shell.nav.admin';
  static const navAdminBadge = 'shell.nav.admin.badge';
  static const navSettings = 'shell.nav.settings';
  static const navHome = 'pending.screen';
  static const offlineBanner = SyncChipKeys.offlineBanner;
  static const syncBadge = SyncChipKeys.syncBadge;
  static const syncNow = SyncChipKeys.syncNow;
  static const syncStatus = SyncChipKeys.syncStatus;
  static const adminPendingBanner = 'shell.admin_pending_banner';
  static const adminReportsBanner = 'admin.reports_banner';
  static const adminBannerDismiss = 'shell.admin_banner.dismiss';
  static const updateReady = 'shell.update_ready';
  static const updateRestart = 'shell.update_restart';
  static const updateDismiss = 'shell.update_dismiss';
}

const _tabPaths = ['/map', '/mine', '/nests', '/stats'];
const _adminPath = '/admin';

enum ShellChrome { tab, detail, fullscreen }

final _fullscreenPaths = RegExp(
  r'^/(nests/(new|[^/]+/(edit|visits|chicks))|observations/[^/]+/edit)(/|$)',
);

ShellChrome chromeFor(String location) {
  if (_fullscreenPaths.hasMatch(location)) return ShellChrome.fullscreen;
  if (_tabPaths.contains(location) || location == '/pending' || location == _adminPath) {
    return ShellChrome.tab;
  }
  return ShellChrome.detail;
}

int? tabIndexFor(String location) {
  if (location.startsWith('/observations') || location.startsWith('/join')) {
    return 1;
  }
  for (var i = 0; i < _tabPaths.length; i++) {
    if (location.startsWith(_tabPaths[i])) return i;
  }
  if (location == _adminPath || location.startsWith('$_adminPath/')) {
    return _tabPaths.length;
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(appUpdateReadyProvider.notifier).check();
    });
  }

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

  List<SbNavItem> _items(bool pending, {int adminBadge = -1}) => pending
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
          if (adminBadge >= 0)
            SbNavItem(
              label: t.shell.nav.admin,
              semanticLabel: adminBadge > 0
                  ? t.shell.nav.admin_badge(count: adminBadge)
                  : null,
              icon: Icons.admin_panel_settings_outlined,
              selectedIcon: Icons.admin_panel_settings_rounded,
              qaKey: ShellKeys.navAdmin,
              badgeCount: adminBadge,
              badgeQaKey: ShellKeys.navAdminBadge,
            ),
        ];

  SbNotice? _adminNotice(Me? user) {
    if (_adminDismissed || !_onMap || user == null || !user.isAdmin) return null;
    final approvals = user.pendingApprovals ?? 0;
    final reports = user.openReports ?? 0;
    if (approvals == 0 && reports == 0) return null;
    final origin = ref.read(appConfigProvider).origin;
    void openWeb(String path) =>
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
            onTap: () => context.push('/admin/validations'),
            qaKey: ShellKeys.adminPendingBanner,
          ),
        if (reports > 0)
          SbNoticeAction(
            label: reports == 1 ? t.shell.admin_reports_one : t.shell.admin_reports_many(count: reports),
            onTap: () => openWeb('/admin/signalements'),
            qaKey: ShellKeys.adminReportsBanner,
          ),
      ],
    );
  }

  SbNotice? _updateNotice() {
    if (!ref.watch(appUpdateReadyProvider)) return null;
    final controller = ref.read(appUpdateReadyProvider.notifier);
    return SbNotice(
      message: t.shell.update_ready,
      kind: SbNoticeKind.success,
      qaKey: ShellKeys.updateReady,
      action: SbNoticeAction(
        label: t.shell.update_restart,
        onTap: controller.restart,
        qaKey: ShellKeys.updateRestart,
      ),
      onDismiss: controller.dismiss,
      dismissLabel: t.shell.update_later,
      dismissQaKey: ShellKeys.updateDismiss,
    );
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(onlineProvider).value ?? true;
    final phase = ref.watch(syncPhaseProvider);
    final user = ref.watch(currentUserProvider);
    _trackOffline(!online);

    final failed = phase == SyncPhase.failed;
    final collapsedOffline = !online && _offlineCollapsed && _onMap && !failed;
    final chip = SyncStatusChip(collapsedOffline: collapsedOffline);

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
    final showAdmin = !pendingAccount && (user?.isAdmin ?? false);
    final items = _items(
      pendingAccount,
      adminBadge: showAdmin ? (user?.pendingApprovals ?? 0) + (user?.openReports ?? 0) : -1,
    );
    final paths = pendingAccount
        ? const ['/pending', '/mine']
        : [..._tabPaths, if (showAdmin) _adminPath];

    final chrome = chromeFor(widget.location);

    return Scaffold(
      body: chrome == ShellChrome.tab
          ? Column(
              children: [
                SbAppBar(
                  titleWidget: const _BrandTitle(),
                  actions: [
                    TutorialHelpButton(location: widget.location),
                    chip,
                    const SizedBox(width: 4),
                    SbAvatarButton(
                      name: user?.pseudonym,
                      semanticLabel: t.shell.avatar_label,
                      onTap: () => context.push('/settings'),
                      qaKey: ShellKeys.navSettings,
                    ),
                  ],
                ),
                SbNoticeStack(
                  notices: [securityNoticeFor(ref, context), notice, cardBannerFor(ref, context), _updateNotice(), pushInviteNoticeFor(ref, onMap: _onMap), _adminNotice(user)],
                ),
                if (_onMap) const FirstStepsBanner(),
                Expanded(child: widget.child),
              ],
            )
          : OfflineStrip(child: widget.child),
      bottomNavigationBar: chrome == ShellChrome.fullscreen
          ? null
          : SbNavBar(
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

class _BrandTitle extends StatelessWidget {
  const _BrandTitle();

  static const _logoHeight = 30.0;
  static const _logoWidth = _logoHeight * 550 / 252 + 16;
  static const _gap = 10.0;

  @override
  Widget build(BuildContext context) {
    final style = SbAppBar.titleStyle(context);
    final name = t.shell.app_name;
    const logo = PartnerLogo(height: _logoHeight, band: true);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: name, style: style),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final nameWidth = painter.width;
        painter.dispose();
        if (constraints.maxWidth < 0.75 * (nameWidth + _gap + _logoWidth)) {
          return Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(fit: BoxFit.scaleDown, child: logo),
          );
        }
        return Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name, maxLines: 1, style: style),
                const SizedBox(width: _gap),
                logo,
              ],
            ),
          ),
        );
      },
    );
  }
}
