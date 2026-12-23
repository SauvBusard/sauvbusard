import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../features/admin/admin_routes.dart';
import '../features/auth/auth_routes.dart';
import '../features/capture/capture_routes.dart';
import '../features/community/community_routes.dart';
import '../features/map/map_routes.dart';
import '../features/nests/nests_routes.dart';
import '../features/observations/observations_routes.dart';
import '../features/settings/settings_routes.dart';
import '../features/stats/stats_routes.dart';
import 'gallery.dart';
import 'shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

List<RouteBase> buildRoutes({bool gallery = false}) => [
      if (gallery)
        GoRoute(path: '/gallery', builder: (context, state) => const GalleryScreen()),
      ...authRoutes(),
      ...captureRoutes(),
      ShellRoute(
        builder: (context, state, child) =>
            AppShell(location: state.uri.path, child: child),
        routes: [
          ...pendingRoutes(),
          ...mapRoutes(),
          ...observationsRoutes(),
          ...nestsRoutes(),
          ...statsRoutes(),
          ...communityRoutes(),
          ...settingsRoutes(),
          ...adminRoutes(),
        ],
      ),
    ];
