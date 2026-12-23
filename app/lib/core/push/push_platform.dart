import 'dart:async';

enum PushPermission { granted, denied, unknown }

sealed class PushEvent {
  const PushEvent();
}

final class PushTokenReceived extends PushEvent {
  const PushTokenReceived(this.token);

  final String token;
}

final class PushRegistrationFailed extends PushEvent {
  const PushRegistrationFailed(this.reason);

  final String reason;
}

final class PushTapped extends PushEvent {
  const PushTapped(this.route);

  final String route;
}

abstract class PushPlatform {
  String get kind;

  Stream<PushEvent> get events;

  Future<bool> available();

  Future<PushPermission> permission();

  Future<PushPermission> requestPermission();

  Future<bool> register();

  Future<void> unregister();

  Future<String?> initialRoute();

  Future<void> openSystemSettings();
}

PushPermission parsePushPermission(Object? value) => switch (value) {
  'granted' => PushPermission.granted,
  'denied' => PushPermission.denied,
  _ => PushPermission.unknown,
};

String fakeFcmToken(String seed) => 'qa$seed:APA91b${'Q' * 140}';

class FakePushPlatform implements PushPlatform {
  FakePushPlatform({
    this.kind = 'fcm',
    this.grant = PushPermission.granted,
    this.isAvailable = true,
    String? token,
    this.launchRoute,
  }) : token = token ?? _defaultToken(kind);

  static String _defaultToken(String kind) {
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    return kind == 'apns'
        ? stamp.padLeft(64, 'a')
        : fakeFcmToken(stamp);
  }

  @override
  final String kind;
  PushPermission grant;
  PushPermission? current;
  bool isAvailable;
  String? token;
  String? launchRoute;
  int registerCalls = 0;
  int unregisterCalls = 0;
  int permissionRequests = 0;
  int settingsOpened = 0;

  final _events = StreamController<PushEvent>.broadcast();

  @override
  Stream<PushEvent> get events => _events.stream;

  void emit(PushEvent event) => _events.add(event);

  void rotateToken(String next) {
    token = next;
    emit(PushTokenReceived(next));
  }

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<PushPermission> permission() async => current ?? PushPermission.unknown;

  @override
  Future<PushPermission> requestPermission() async {
    permissionRequests++;
    return current = grant;
  }

  @override
  Future<bool> register() async {
    registerCalls++;
    if (!isAvailable) return false;
    final value = token;
    if (value != null) scheduleMicrotask(() => _events.add(PushTokenReceived(value)));
    return true;
  }

  @override
  Future<void> unregister() async => unregisterCalls++;

  @override
  Future<String?> initialRoute() async {
    final route = launchRoute;
    launchRoute = null;
    return route;
  }

  @override
  Future<void> openSystemSettings() async => settingsOpened++;
}
