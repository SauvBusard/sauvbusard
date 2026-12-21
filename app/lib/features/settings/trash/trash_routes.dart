import 'package:go_router/go_router.dart';

import 'trash_screen.dart';

List<RouteBase> trashRoutes() => [
  GoRoute(path: '/settings/trash', builder: (_, _) => const TrashScreen()),
];
