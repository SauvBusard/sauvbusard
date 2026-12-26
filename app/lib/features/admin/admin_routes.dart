import 'package:go_router/go_router.dart';

import '../notifications/admin_message_form_screen.dart';
import '../notifications/admin_messages_screen.dart';
import 'admin_home_screen.dart';
import 'admin_models.dart';
import 'admin_report_detail_screen.dart';
import 'admin_reports_screen.dart';
import 'card_viewer_screen.dart';
import 'user_detail_screen.dart';
import 'users_screen.dart';
import 'validations_screen.dart';

List<RouteBase> adminRoutes() => [
  GoRoute(path: '/admin', builder: (_, _) => const AdminHomeScreen()),
  GoRoute(path: '/admin/validations', builder: (_, _) => const ValidationsScreen()),
  GoRoute(path: '/admin/reports', builder: (_, _) => const AdminReportsScreen()),
  GoRoute(
    path: '/admin/reports/:type/:id',
    builder: (_, state) => switch (state.extra) {
      final AdminReportGroup group => AdminReportDetailScreen(group: group),
      _ => const AdminReportsScreen(),
    },
  ),
  GoRoute(path: '/admin/messages', builder: (_, _) => const AdminMessagesScreen()),
  GoRoute(path: '/admin/messages/new', builder: (_, _) => const AdminMessageFormScreen()),
  GoRoute(path: '/admin/users', builder: (_, _) => const UsersScreen()),
  GoRoute(
    path: '/admin/users/:id',
    builder: (_, state) => AdminUserScreen(id: state.pathParameters['id']!),
  ),
  GoRoute(
    path: '/admin/users/:id/card',
    builder: (_, state) => AdminCardViewerScreen(userId: state.pathParameters['id']!),
  ),
];
