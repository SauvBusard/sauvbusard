import 'package:go_router/go_router.dart';

import '../../core/ui/coming_soon.dart';
import '../../i18n/strings.g.dart';

List<RouteBase> statsRoutes() => [
      GoRoute(
        path: '/stats',
        builder: (_, _) => ComingSoonScreen(title: t.stats.title),
      ),
    ];
