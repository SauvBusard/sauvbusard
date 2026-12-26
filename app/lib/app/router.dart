import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/session.dart';
import '../core/device/providers.dart';
import 'routes.dart';

const _publicPaths = {
  '/login',
  '/login/mfa',
  '/register',
  '/recover',
  '/privacy',
  '/rules',
  '/photo-editor',
  '/gallery',
};
const _guestOnlyPaths = {
  '/login',
  '/login/mfa',
  '/register',
  '/recover',
  '/splash',
  '/consent',
  '/terms',
  '/recovery-codes',
  '/deletion',
  '/account-blocked',
};
const _pendingPaths = {
  '/pending',
  '/pending/resubmit',
  '/mine',
  '/capture',
  '/photo-editor',
  '/location-picker',
  '/video-trim',
  '/privacy',
  '/rules',
};
const _pendingPrefixes = ['/settings', '/about', '/observations', '/join'];

bool _pendingAllows(String location) =>
    _pendingPaths.contains(location) ||
    _pendingPrefixes.any(location.startsWith);

String? redirectFor(
  SessionState session,
  String location, {
  bool recoveryCodesPending = false,
}) {
  switch (session) {
    case SessionRestoring():
      return location == '/splash' ? null : '/splash';
    case SessionSignedOut():
      return _publicPaths.contains(location) ? null : '/login';
    case SessionBlocked():
      return location == '/account-blocked' || location == '/privacy' || location == '/rules'
          ? null
          : '/account-blocked';
    case SessionSignedIn(:final user):
      if (user.consentRequired) {
        return location == '/consent' || location == '/privacy'
            ? null
            : '/consent';
      }
      if (user.termsRequired) {
        return location == '/terms' || location == '/rules' ? null : '/terms';
      }
      if (recoveryCodesPending) {
        return location == '/recovery-codes' ? null : '/recovery-codes';
      }
      if (user.deletionPending) {
        return location == '/deletion' || location == '/privacy'
            ? null
            : '/deletion';
      }
      if (user.isPending) {
        if (_pendingAllows(location)) return null;
        return '/pending';
      }
      if (location.startsWith('/admin') && !user.isAdmin) return '/map';
      return _guestOnlyPaths.contains(location) ? '/map' : null;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.listen(pendingRecoveryCodesProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);
  final router = GoRouter(
    initialLocation: '/map',
    refreshListenable: refresh,
    navigatorKey: rootNavigatorKey,
    redirect: (context, state) =>
        redirectFor(
          ref.read(sessionProvider),
          state.uri.path,
          recoveryCodesPending: ref.read(pendingRecoveryCodesProvider) != null,
        ),
    routes: buildRoutes(
      gallery: kDebugMode || ref.read(appConfigProvider).qaMode,
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});
