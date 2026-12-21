import 'package:go_router/go_router.dart';

import '../../core/ui/coming_soon.dart';
import '../../i18n/strings.g.dart';
import 'about_screen.dart';
import 'settings_screen.dart';

List<RouteBase> settingsRoutes() => [
      GoRoute(
        path: '/settings',
        builder: (_, _) => const SettingsScreen(),
        routes: [
          GoRoute(
            path: 'delete',
            builder: (_, _) =>
                ComingSoonScreen(title: t.settings.delete_title),
          ),
          GoRoute(
            path: 'audit',
            builder: (_, _) => ComingSoonScreen(title: t.settings.audit_title),
          ),
        ],
      ),
      GoRoute(path: '/about', builder: (_, _) => const AboutScreen()),
    ];
