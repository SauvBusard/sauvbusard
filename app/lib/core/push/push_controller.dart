import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart';
import '../api/problem.dart';
import '../auth/session.dart';
import '../db/daos.dart';
import '../db/db_provider.dart';
import '../device/providers.dart';
import 'device_push_platforms.dart';
import 'push_platform.dart';

final pushPlatformProvider = Provider<PushPlatform?>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return FakePushPlatform();
  if (kIsWeb) return null;
  if (Platform.isIOS) return ApnsPushPlatform();
  if (Platform.isAndroid) return FcmPushPlatform();
  return null;
});

enum PushStatus {
  off,
  registering,
  active,
  permissionDenied,
  unavailable,
  limitReached,
  forbidden,
  failed,
}

@immutable
class PushState {
  const PushState({
    this.available = false,
    this.enabled = false,
    this.status = PushStatus.off,
  });

  final bool available;
  final bool enabled;
  final PushStatus status;
}

bool pushEligible(Me? user) =>
    user != null &&
    user.isAdmin &&
    user.status == AccountStatus.active &&
    !user.deletionPending;

String? adminPathForPushRoute(String route) {
  final uri = Uri.tryParse(route);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (uri.path == '/admin/accounts' && uri.queryParameters['status'] == 'pending') {
    return '/admin/validations';
  }
  return null;
}

String _enabledKey(String user) => 'push.enabled.$user';
String _deviceKey(String user) => 'push.device.$user';
String _tokenKey(String user) => 'push.token.$user';

class PushController extends Notifier<PushState> {
  StreamSubscription<PushEvent>? _sub;
  AppLifecycleListener? _lifecycle;
  String? _user;
  String? _pendingRoute;
  Future<void> _queue = Future.value();

  PushPlatform? get _platform => ref.read(pushPlatformProvider);

  @override
  PushState build() {
    final platform = ref.watch(pushPlatformProvider);
    if (platform == null) return const PushState();
    _sub = platform.events.listen(_onEvent);
    _lifecycle = AppLifecycleListener(onResume: _onResume);
    final hooks = ref.read(logoutHooksProvider)..add(beforeLogout);
    ref.onDispose(() {
      hooks.remove(beforeLogout);
      _sub?.cancel();
      _lifecycle?.dispose();
    });
    ref.listen(sessionProvider, (_, _) => _serial(_syncUser));
    Future<void>.microtask(() async {
      final route = await platform.initialRoute().catchError((Object _) => null);
      if (route != null) _pendingRoute = route;
      await _serial(_syncUser);
    });
    return const PushState();
  }

  Future<void> _serial(Future<void> Function() body) {
    final next = _queue.then((_) => body()).catchError((Object _) {});
    _queue = next;
    return next;
  }

  void _set(PushStatus status, {bool? enabled}) {
    state = PushState(
      available: _user != null,
      enabled: enabled ?? state.enabled,
      status: status,
    );
  }

  Future<void> _syncUser() async {
    final session = ref.read(sessionProvider);
    if (session is SessionRestoring) return;
    final user = session is SessionSignedIn ? session.user : null;
    final id = pushEligible(user) ? user!.id : null;
    if (id != _user) {
      final previous = _user;
      _user = id;
      if (previous != null && user?.id == previous) await _forgetDevice(previous);
      if (id == null) {
        state = const PushState();
      } else if (!await _platform!.available()) {
        _set(PushStatus.unavailable, enabled: false);
      } else {
        final enabled = await _kv.pref(_enabledKey(id)) == 'true';
        _set(enabled ? PushStatus.registering : PushStatus.off, enabled: enabled);
        if (enabled) {
          await _activate(request: false);
        } else if (await _kv.pref(_deviceKey(id)) != null) {
          await _dropServerDevice(id);
        }
      }
    }
    _flushRoute(user);
  }

  KvDao get _kv => ref.read(kvDaoProvider);

  Future<void> _activate({required bool request}) async {
    final platform = _platform;
    if (platform == null || _user == null) return;
    if (!await platform.available()) {
      _set(PushStatus.unavailable, enabled: false);
      return;
    }
    var permission = await platform.permission();
    if (request || permission == PushPermission.unknown) {
      permission = await platform.requestPermission();
    }
    if (permission != PushPermission.granted) {
      _set(PushStatus.permissionDenied);
      return;
    }
    _set(PushStatus.registering);
    if (!await platform.register()) _set(PushStatus.unavailable, enabled: false);
  }

  Future<void> enable() => _serial(() async {
    final user = _user;
    final platform = _platform;
    if (user == null || platform == null) return;
    if (!await platform.available()) {
      _set(PushStatus.unavailable, enabled: false);
      return;
    }
    await _kv.setPref(_enabledKey(user), 'true');
    _set(PushStatus.registering, enabled: true);
    await _activate(request: true);
  });

  Future<void> retry() => _serial(() async {
    if (_user == null || !state.enabled) return;
    await _activate(request: true);
  });

  Future<void> disable() => _serial(() async {
    final user = _user;
    if (user == null) return;
    await _kv.setPref(_enabledKey(user), 'false');
    _set(PushStatus.off, enabled: false);
    await _dropServerDevice(user);
    await _platform?.unregister();
  });

  Future<void> beforeLogout() => _serial(() async {
    final user = _user;
    if (user == null) return;
    await _dropServerDevice(user);
    await _platform?.unregister();
  });

  Future<void> openSystemSettings() async => _platform?.openSystemSettings();

  void _onResume() {
    if (state.status == PushStatus.permissionDenied) {
      unawaited(_serial(() => _activate(request: false)));
    }
  }

  void _onEvent(PushEvent event) {
    switch (event) {
      case PushTokenReceived(:final token):
        unawaited(_serial(() => _send(token)));
      case PushRegistrationFailed():
        if (state.enabled) _set(PushStatus.failed);
      case PushTapped(:final route):
        _pendingRoute = route;
        _flushRoute(ref.read(currentUserProvider));
    }
  }

  Future<void> _send(String token) async {
    final user = _user;
    final platform = _platform;
    if (user == null || platform == null || !state.enabled) return;
    final previousToken = await _kv.pref(_tokenKey(user));
    if (previousToken != null && previousToken != token) await _dropServerDevice(user);
    try {
      final device = await ref.read(apiClientProvider).post(
        '/me/push-devices',
        (d) => d as Map<String, dynamic>,
        body: {'platform': platform.kind, 'token': token},
      );
      await _kv.setPref(_deviceKey(user), device['id'] as String);
      await _kv.setPref(_tokenKey(user), token);
      _set(PushStatus.active);
    } on ApiException catch (e) {
      _set(switch (e.code) {
        'device_limit_reached' => PushStatus.limitReached,
        'forbidden' => PushStatus.forbidden,
        _ => PushStatus.failed,
      });
    }
  }

  Future<void> _dropServerDevice(String user) async {
    final device = await _kv.pref(_deviceKey(user));
    if (device == null) return;
    try {
      await ref.read(apiClientProvider).delete('/me/push-devices/$device', (_) => null);
    } on ApiException catch (e) {
      if (e.status != 404 && e.status != 401 && e.status != 403) return;
    }
    await _forgetDevice(user);
  }

  Future<void> _forgetDevice(String user) async {
    await _kv.removePref(_deviceKey(user));
    await _kv.removePref(_tokenKey(user));
  }

  void _flushRoute(Me? user) {
    final route = _pendingRoute;
    if (route == null) return;
    final session = ref.read(sessionProvider);
    if (session is SessionRestoring || session is SessionSignedOut) return;
    _pendingRoute = null;
    if (!pushEligible(user)) return;
    final path = adminPathForPushRoute(route);
    if (path == null) return;
    final origin = ref.read(appConfigProvider).origin;
    unawaited(ref.read(externalNavigatorProvider).open(Uri.parse('$origin$path')));
  }
}

final pushControllerProvider = NotifierProvider<PushController, PushState>(PushController.new);
