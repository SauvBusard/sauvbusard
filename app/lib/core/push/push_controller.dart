import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../api/models.dart';
import '../api/problem.dart';
import '../auth/session.dart';
import '../db/daos.dart';
import '../db/db_provider.dart';
import '../device/providers.dart';
import 'device_push_platforms.dart';
import 'push_platform.dart';

final pushPlatformProvider = Provider<PushPlatform?>((ref) {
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
  failed,
}

@immutable
class PushState {
  const PushState({
    this.available = false,
    this.enabled = false,
    this.status = PushStatus.off,
    this.invitable = false,
  });

  final bool available;
  final bool enabled;
  final PushStatus status;
  final bool invitable;
}

@immutable
class PushDeviceResult {
  const PushDeviceResult({
    required this.deviceId,
    required this.outcome,
    this.reason,
  });

  factory PushDeviceResult.fromJson(Map<String, dynamic> json) => PushDeviceResult(
    deviceId: json['device_id'] as String? ?? '',
    outcome: json['outcome'] as String? ?? 'failed',
    reason: json['reason'] as String?,
  );

  final String deviceId;
  final String outcome;
  final String? reason;
}

class PushTestReport {
  const PushTestReport({required this.results, required this.localDeviceId});

  final List<PushDeviceResult> results;
  final String? localDeviceId;

  PushDeviceResult? get local {
    for (final r in results) {
      if (r.deviceId == localDeviceId) return r;
    }
    return results.isEmpty ? null : results.first;
  }
}

bool pushEligible(Me? user) =>
    user != null &&
    user.status == AccountStatus.active &&
    !user.deletionPending;

final _messageRoute = RegExp(r'^/messages/([0-9a-fA-F-]{36})$');

String? appPathForPushRoute(String route, Me? user) {
  final uri = Uri.tryParse(route);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  if (uri.path == '/admin/accounts' && uri.queryParameters['status'] == 'pending') {
    return (user?.isAdmin ?? false) ? '/admin/validations' : null;
  }
  final message = _messageRoute.firstMatch(uri.path);
  if (message != null) return '/settings/messages/${message.group(1)}';
  if (uri.path == '/settings') return '/settings';
  return null;
}

String _enabledKey(String user) => 'push.enabled.$user';
String _deviceKey(String user) => 'push.device.$user';
String _tokenKey(String user) => 'push.token.$user';
String _registeredKey(String user) => 'push.registered_at.$user';
String _inviteKey(String user) => 'push.invite.$user';

const _reregisterAfter = Duration(hours: 12);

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

  void _set(PushStatus status, {bool? enabled, bool? invitable}) {
    state = PushState(
      available: _user != null,
      enabled: enabled ?? state.enabled,
      status: status,
      invitable: invitable ?? state.invitable,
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
        final preference = await _kv.pref(_enabledKey(id));
        final enabled = preference == 'true';
        final invitable = preference == null && await _kv.pref(_inviteKey(id)) == null;
        _set(
          enabled ? PushStatus.registering : PushStatus.off,
          enabled: enabled,
          invitable: invitable,
        );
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
      _set(PushStatus.unavailable, enabled: false, invitable: false);
      return;
    }
    await _kv.setPref(_enabledKey(user), 'true');
    _set(PushStatus.registering, enabled: true, invitable: false);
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
    _set(PushStatus.off, enabled: false, invitable: false);
    await _dropServerDevice(user);
    await _platform?.unregister();
  });

  Future<void> beforeLogout() => _serial(() async {
    final user = _user;
    if (user == null) return;
    await _dropServerDevice(user);
    await _platform?.unregister();
  });

  Future<void> dismissInvite() => _serial(() async {
    final user = _user;
    if (user == null) return;
    await _kv.setPref(_inviteKey(user), 'dismissed');
    _set(state.status, invitable: false);
  });

  Future<void> openSystemSettings() async => _platform?.openSystemSettings();

  Future<PushTestReport> sendTest() async {
    final user = _user;
    final body = await ref.read(apiClientProvider).post(
      '/me/push-devices/test',
      (d) => d as Map<String, dynamic>,
    );
    final results = [
      for (final r in (body['results'] as List<dynamic>? ?? const []))
        PushDeviceResult.fromJson(r as Map<String, dynamic>),
    ];
    final deviceId = user == null ? null : await _kv.pref(_deviceKey(user));
    final report = PushTestReport(results: results, localDeviceId: deviceId);
    if (user != null && deviceId != null) {
      final mine = results.where((r) => r.deviceId == deviceId);
      if (mine.isNotEmpty && mine.first.outcome == 'gone') {
        await _forgetDevice(user);
        _set(PushStatus.failed);
      }
    }
    return report;
  }

  void _onResume() {
    if (state.status == PushStatus.permissionDenied) {
      unawaited(_serial(() => _activate(request: false)));
    } else if (state.status == PushStatus.active) {
      unawaited(_serial(_refreshRegistration));
    }
  }

  Future<void> _refreshRegistration() async {
    final user = _user;
    if (user == null || state.status != PushStatus.active) return;
    final token = await _kv.pref(_tokenKey(user));
    if (token == null) return;
    final at = DateTime.tryParse(await _kv.pref(_registeredKey(user)) ?? '');
    final now = ref.read(clockProvider).now();
    if (at != null && now.difference(at) < _reregisterAfter) return;
    await _send(token);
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
      await _kv.setPref(_registeredKey(user), ref.read(clockProvider).now().toUtc().toIso8601String());
      _set(PushStatus.active);
    } on ApiException catch (e) {
      _set(switch (e.code) {
        'device_limit_reached' => PushStatus.limitReached,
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
    await _kv.removePref(_registeredKey(user));
  }

  void _flushRoute(Me? user) {
    final route = _pendingRoute;
    if (route == null) return;
    final session = ref.read(sessionProvider);
    if (session is SessionRestoring || session is SessionSignedOut) return;
    _pendingRoute = null;
    if (!pushEligible(user)) return;
    final path = appPathForPushRoute(route, user);
    if (path == null) return;
    ref.read(routerProvider).go(path);
  }
}

final pushControllerProvider = NotifierProvider<PushController, PushState>(PushController.new);
