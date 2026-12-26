import 'package:go_router/go_router.dart';

import '../../app/routes.dart' show rootNavigatorKey;
import '../../core/ui/offline_strip.dart';
import '../history/history_models.dart';
import '../history/history_screen.dart';
import 'chick_form_screen.dart';
import 'nest_detail_screen.dart';
import 'nest_form_screen.dart';
import 'nests_list_screen.dart';
import 'visit_form_screen.dart';

List<RouteBase> nestsRoutes() => [
  GoRoute(
    path: '/nests',
    builder: (_, _) => const NestsListScreen(),
    routes: [
      GoRoute(
        path: 'new',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, state) => OfflineStrip(
          child: NestFormScreen(prefill: state.extra as NestPrefill?),
        ),
      ),
      GoRoute(
        path: ':id',
        builder: (_, state) =>
            NestDetailScreen(id: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'history',
            builder: (_, state) => HistoryScreen(
              entity: HistoryEntity.nest,
              id: state.pathParameters['id']!,
            ),
          ),
          GoRoute(
            path: 'edit',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) => OfflineStrip(
              child: NestFormScreen(editId: state.pathParameters['id']),
            ),
          ),
          GoRoute(
            path: 'visits/new',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) => OfflineStrip(
              child: VisitFormScreen(nestId: state.pathParameters['id']!),
            ),
          ),
          GoRoute(
            path: 'visits/:visitId/edit',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) => OfflineStrip(
              child: VisitFormScreen(
                nestId: state.pathParameters['id']!,
                visitId: state.pathParameters['visitId'],
              ),
            ),
          ),
          GoRoute(
            path: 'chicks/new',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) => OfflineStrip(
              child: ChickFormScreen(nestId: state.pathParameters['id']!),
            ),
          ),
          GoRoute(
            path: 'chicks/:chickId/edit',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) => OfflineStrip(
              child: ChickFormScreen(
                nestId: state.pathParameters['id']!,
                chickId: state.pathParameters['chickId'],
              ),
            ),
          ),
        ],
      ),
    ],
  ),
];
