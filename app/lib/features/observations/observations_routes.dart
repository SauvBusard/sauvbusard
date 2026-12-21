import 'package:go_router/go_router.dart';

import '../capture/capture_screen.dart';
import 'mine_screen.dart';
import 'observation_detail_screen.dart';

List<RouteBase> observationsRoutes() => [
  GoRoute(path: '/mine', builder: (_, _) => const MineScreen()),
  GoRoute(
    path: '/observations/:id',
    builder: (_, state) =>
        ObservationDetailScreen(id: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/observations/:id/edit',
    builder: (_, state) => CaptureScreen(editId: state.pathParameters['id']),
  ),
];
