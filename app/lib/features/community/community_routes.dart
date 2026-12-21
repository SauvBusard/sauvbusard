import 'package:go_router/go_router.dart';

import '../../core/ui/coming_soon.dart';
import '../../i18n/strings.g.dart';

List<RouteBase> communityRoutes() => [
      GoRoute(
        path: '/users/:id',
        builder: (_, _) => ComingSoonScreen(title: t.community.profile_title),
      ),
    ];
