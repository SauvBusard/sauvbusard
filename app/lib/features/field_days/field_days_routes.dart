import 'package:go_router/go_router.dart';

import '../../app/routes.dart' show rootNavigatorKey;
import '../../core/ui/offline_strip.dart';
import 'field_day_form_screen.dart';
import 'field_days_list_screen.dart';
import 'home_commune_screen.dart';

List<RouteBase> fieldDaysRoutes() => [
  GoRoute(
    path: '/settings/field-days',
    builder: (_, _) => const FieldDaysListScreen(),
    routes: [
      GoRoute(
        path: 'new',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, state) => OfflineStrip(
          child: FieldDayFormScreen(
            initialDay: state.uri.queryParameters['day'],
          ),
        ),
      ),
      GoRoute(
        path: ':id',
        parentNavigatorKey: rootNavigatorKey,
        builder: (_, state) => OfflineStrip(
          child: FieldDayFormScreen(id: state.pathParameters['id']),
        ),
      ),
    ],
  ),
  GoRoute(
    path: '/settings/home-commune',
    builder: (_, _) => const HomeCommuneScreen(),
  ),
];
