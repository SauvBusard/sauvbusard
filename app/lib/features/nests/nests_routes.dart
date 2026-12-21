import 'package:go_router/go_router.dart';

import '../../app/routes.dart' show rootNavigatorKey;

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
        builder: (_, _) => const NestFormScreen(),
      ),
      GoRoute(
        path: ':id',
        builder: (_, state) =>
            NestDetailScreen(id: state.pathParameters['id']!),
        routes: [
          GoRoute(
            path: 'edit',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) =>
                NestFormScreen(editId: state.pathParameters['id']),
          ),
          GoRoute(
            path: 'visits/new',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) =>
                VisitFormScreen(nestId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'visits/:visitId/edit',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) => VisitFormScreen(
              nestId: state.pathParameters['id']!,
              visitId: state.pathParameters['visitId'],
            ),
          ),
          GoRoute(
            path: 'chicks/new',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) =>
                ChickFormScreen(nestId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: 'chicks/:chickId/edit',
            parentNavigatorKey: rootNavigatorKey,
            builder: (_, state) => ChickFormScreen(
              nestId: state.pathParameters['id']!,
              chickId: state.pathParameters['chickId'],
            ),
          ),
        ],
      ),
    ],
  ),
];
