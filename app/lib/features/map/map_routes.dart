import 'package:go_router/go_router.dart';

import 'map_screen.dart';

List<RouteBase> mapRoutes() => [
      GoRoute(path: '/map', builder: (_, _) => const MapScreen()),
    ];
