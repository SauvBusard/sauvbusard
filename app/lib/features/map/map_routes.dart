import 'package:go_router/go_router.dart';

import 'join_screen.dart';
import 'map_screen.dart';

List<RouteBase> mapRoutes() => [
  GoRoute(path: '/map', builder: (_, _) => const MapScreen()),
  GoRoute(
    path: '/join/:id',
    builder: (_, state) => JoinScreen(
      id: state.pathParameters['id']!,
      nest: state.uri.queryParameters['kind'] == 'nest',
    ),
  ),
];
