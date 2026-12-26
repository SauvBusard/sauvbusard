import 'package:go_router/go_router.dart';

import '../feedback/feedback_screen.dart';
import '../field_days/field_days_routes.dart';
import '../glossary/glossary_screen.dart';
import '../notifications/message_screen.dart';
import '../notifications/messages_screen.dart';
import '../onboarding/tutorial_screen.dart';
import 'about_screen.dart';
import 'blocked_screen.dart';
import 'delete_account_screen.dart';
import 'edit_profile_screen.dart';
import 'identity_screen.dart';
import 'membership_card_screen.dart';
import 'my_reports_screen.dart';
import 'security_journal_screen.dart';
import 'security_screen.dart';
import 'settings_screen.dart';
import 'trash/trash_routes.dart';

GoRoute _page(String path, GoRouterWidgetBuilder builder) =>
    GoRoute(path: path, builder: builder);

List<RouteBase> settingsRoutes() => [
  _page('/settings', (_, _) => const SettingsScreen()),
  _page('/settings/profile', (_, _) => const EditProfileScreen()),
  _page('/settings/identity', (_, _) => const IdentityScreen()),
  _page('/settings/security', (_, _) => const SecurityScreen()),
  _page('/settings/security/journal', (_, _) => const SecurityJournalScreen()),
  _page(
    '/settings/membership-card',
    (_, state) => MembershipCardScreen(
      autoStart: state.uri.queryParameters['replace'] == '1',
    ),
  ),
  _page('/settings/membership-card/view', (_, _) => const MembershipCardViewerScreen()),
  _page('/settings/blocked', (_, _) => const BlockedScreen()),
  _page('/settings/reports', (_, _) => const MyReportsScreen()),
  _page('/settings/delete', (_, _) => const DeleteAccountScreen()),
  _page('/settings/tutorial', (_, _) => const TutorialScreen()),
  _page('/settings/glossary', (_, _) => const GlossaryScreen()),
  _page('/settings/feedback', (_, _) => const FeedbackScreen()),
  _page('/settings/messages', (_, _) => const MessagesScreen()),
  _page(
    '/settings/messages/:id',
    (_, state) => MessageScreen(id: state.pathParameters['id']!),
  ),
  _page('/about', (_, _) => const AboutScreen()),
  ...trashRoutes(),
  ...fieldDaysRoutes(),
];
