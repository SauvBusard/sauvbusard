import 'package:go_router/go_router.dart';

import 'about_screen.dart';
import 'audit_screen.dart';
import 'delete_account_screen.dart';
import 'settings_screen.dart';

List<RouteBase> settingsRoutes() => [
  GoRoute(
    path: '/settings',
    builder: (_, _) => const SettingsScreen(),
    routes: [
      GoRoute(path: 'delete', builder: (_, _) => const DeleteAccountScreen()),
      GoRoute(path: 'audit', builder: (_, _) => const AuditScreen()),
    ],
  ),
  GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
];
