import 'package:go_router/go_router.dart';

import '../../core/ui/coming_soon.dart';
import '../../i18n/strings.g.dart';

List<RouteBase> nestsRoutes() => [
      GoRoute(
        path: '/nests',
        builder: (_, _) => ComingSoonScreen(title: t.nests.title),
        routes: [
          GoRoute(
            path: 'new',
            builder: (_, _) => ComingSoonScreen(title: t.nests.new_title),
          ),
          GoRoute(
            path: ':id',
            builder: (_, _) => ComingSoonScreen(title: t.nests.detail_title),
            routes: [
              GoRoute(
                path: 'edit',
                builder: (_, _) => ComingSoonScreen(title: t.nests.edit_title),
              ),
              GoRoute(
                path: 'visits/new',
                builder: (_, _) => ComingSoonScreen(title: t.nests.visit_title),
              ),
              GoRoute(
                path: 'chicks/new',
                builder: (_, _) => ComingSoonScreen(title: t.nests.chick_title),
              ),
            ],
          ),
        ],
      ),
    ];
