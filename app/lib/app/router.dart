import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/auth/session.dart';
import '../core/device/providers.dart';
import 'routes.dart';

const _publicPaths = {'/login', '/register', '/privacy', '/gallery'};
const _guestOnlyPaths = {'/login', '/register', '/splash', '/consent'};

String? redirectFor(SessionState session, String location) {
  switch (session) {
    case SessionRestoring():
      return location == '/splash' ? null : '/splash';
    case SessionSignedOut():
      return _publicPaths.contains(location) ? null : '/login';
    case SessionSignedIn(:final consentRequired):
      if (consentRequired) {
        return location == '/consent' || location == '/privacy'
            ? null
            : '/consent';
      }
      return _guestOnlyPaths.contains(location) ? '/map' : null;
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier<int>(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);
  final router = GoRouter(
    initialLocation: '/map',
    refreshListenable: refresh,
    navigatorKey: rootNavigatorKey,
    redirect: (context, state) =>
        redirectFor(ref.read(sessionProvider), state.uri.path),
    routes: buildRoutes(
      gallery: kDebugMode || ref.read(appConfigProvider).qaMode,
    ),
  );
  ref.onDispose(router.dispose);
  return router;
});
