import 'package:go_router/go_router.dart';

import 'stats_screen.dart';

List<RouteBase> statsRoutes() => [
      GoRoute(path: '/stats', builder: (_, _) => const StatsScreen()),
    ];
