import 'package:go_router/go_router.dart';

import 'consent_screen.dart';
import 'login_screen.dart';
import 'privacy_screen.dart';
import 'register_screen.dart';
import 'splash_screen.dart';

List<RouteBase> authRoutes() => [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(path: '/consent', builder: (_, _) => const ConsentScreen()),
      GoRoute(path: '/privacy', builder: (_, _) => const PrivacyScreen()),
    ];
