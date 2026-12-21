import 'package:go_router/go_router.dart';

import 'profile_screen.dart';

List<RouteBase> communityRoutes() => [
  GoRoute(
    path: '/users/:id',
    builder: (_, state) => ProfileScreen(userId: state.pathParameters['id']!),
  ),
];
