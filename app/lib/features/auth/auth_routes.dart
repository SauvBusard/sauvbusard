import 'package:go_router/go_router.dart';

import 'blocked_screen.dart';
import 'consent_screen.dart';
import 'deletion_screen.dart';
import 'login_screen.dart';
import 'mfa_screen.dart';
import 'pending_screen.dart';
import 'privacy_screen.dart';
import 'recover_screen.dart';
import 'recovery_codes_screen.dart';
import 'register_screen.dart';
import 'resubmit_screen.dart';
import 'rules_screen.dart';
import 'splash_screen.dart';

List<RouteBase> authRoutes() => [
  GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
  GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
  GoRoute(
    path: '/login/mfa',
    builder: (_, state) =>
        MfaScreen(mfaToken: state.extra is String ? state.extra as String : null),
  ),
  GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
  GoRoute(path: '/recover', builder: (_, _) => const RecoverScreen()),
  GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
  GoRoute(path: '/terms', builder: (_, _) => const TermsScreen()),
  GoRoute(path: '/rules', builder: (_, _) => const RulesScreen()),
  GoRoute(path: '/privacy', builder: (_, _) => const PrivacyScreen()),
  GoRoute(
    path: '/recovery-codes',
    builder: (_, _) => const RecoveryCodesScreen(),
  ),
  GoRoute(path: '/deletion', builder: (_, _) => const DeletionScreen()),
  GoRoute(path: '/account-blocked', builder: (_, _) => const BlockedScreen()),
  GoRoute(path: '/pending/resubmit', builder: (_, _) => const ResubmitScreen()),
];

List<RouteBase> pendingRoutes() => [
  GoRoute(path: '/pending', builder: (_, _) => const PendingScreen()),
];
