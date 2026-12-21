import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/device/providers.dart';
import '../core/qa/qa_id.dart';
import '../core/sync/sync_engine.dart';
import '../features/capture/capture_keys.dart';
import '../i18n/strings.g.dart';

abstract final class ShellKeys {
  static const navMap = 'shell.nav.map';
  static const navMine = 'shell.nav.mine';
  static const navNests = 'shell.nav.nests';
  static const navStats = 'shell.nav.stats';
  static const navSettings = 'shell.nav.settings';
  static const offlineBanner = 'shell.offline_banner';
  static const syncBadge = 'shell.sync_badge';
  static const syncNow = 'shell.sync_now';
  static const syncStatus = 'sync.status';
}

const _tabs = <({String path, String key, IconData icon})>[
  (path: '/map', key: ShellKeys.navMap, icon: Icons.map_outlined),
  (path: '/mine', key: ShellKeys.navMine, icon: Icons.list_alt),
  (path: '/nests', key: ShellKeys.navNests, icon: Icons.egg_outlined),
  (path: '/stats', key: ShellKeys.navStats, icon: Icons.bar_chart),
  (path: '/settings', key: ShellKeys.navSettings, icon: Icons.settings_outlined),
];

int tabIndexFor(String location) {
  if (location.startsWith('/observations') || location.startsWith('/join')) {
    return 1;
  }
  for (var i = 0; i < _tabs.length; i++) {
    if (location.startsWith(_tabs[i].path)) return i;
  }
  if (location.startsWith('/about')) return 4;
  return 0;
}

String _tabLabel(int index) => switch (index) {
      0 => t.shell.nav.map,
      1 => t.shell.nav.mine,
      2 => t.shell.nav.nests,
      3 => t.shell.nav.stats,
      _ => t.shell.nav.settings,
    };

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});

  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = tabIndexFor(location);
    final showFab = location == '/map' || location == '/mine';
    return Scaffold(
      body: Column(
        children: [
          const _StatusStrip(),
          Expanded(child: child),
        ],
      ),
      floatingActionButton: showFab
          ? QaId(
              CaptureKeys.fab,
              child: FloatingActionButton.extended(
                heroTag: 'capture-fab',
                onPressed: () => context.push('/capture'),
                icon: const Icon(Icons.add),
                label: Text(t.shell.add_observation),
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (i) => context.go(_tabs[i].path),
        destinations: [
          for (var i = 0; i < _tabs.length; i++)
            QaId(
              _tabs[i].key,
              child: NavigationDestination(
                icon: Icon(_tabs[i].icon),
                label: _tabLabel(i),
              ),
            ),
        ],
      ),
    );
  }
}

class _StatusStrip extends ConsumerWidget {
  const _StatusStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final online = ref.watch(onlineProvider).value ?? true;
    final pending = ref.watch(syncStatusProvider).value ?? 0;
    final phase = ref.watch(syncPhaseProvider);
    final statusText = switch (phase) {
      SyncPhase.upToDate => t.sync.up_to_date,
      SyncPhase.syncing => t.sync.syncing,
      SyncPhase.failed => t.sync.failed,
      SyncPhase.idle => null,
    };
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t.shell.app_name,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (statusText != null)
                    Flexible(
                      child: QaId(
                        ShellKeys.syncStatus,
                        child: Text(
                          statusText,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  QaId(
                    ShellKeys.syncBadge,
                    child: Badge(
                      isLabelVisible: true,
                      label: Text('$pending'),
                      backgroundColor: pending == 0
                          ? theme.colorScheme.outline
                          : theme.colorScheme.secondary,
                      textColor: pending == 0
                          ? theme.colorScheme.surface
                          : theme.colorScheme.onSecondary,
                      child: const Icon(Icons.cloud_sync_outlined),
                    ),
                  ),
                  QaId(
                    ShellKeys.syncNow,
                    child: IconButton(
                      tooltip: t.shell.sync_now,
                      onPressed: () => ref.read(syncEngineProvider).syncNow(),
                      icon: const Icon(Icons.sync),
                    ),
                  ),
                ],
              ),
            ),
            if (!online)
              QaId(
                ShellKeys.offlineBanner,
                child: Container(
                  width: double.infinity,
                  color: theme.colorScheme.errorContainer,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.cloud_off,
                        size: 18,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          t.shell.offline_banner,
                          style: TextStyle(
                            color: theme.colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
