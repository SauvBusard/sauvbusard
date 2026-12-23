import 'dart:async';

import 'package:flutter/services.dart';

import 'push_platform.dart';

const pushChannel = MethodChannel('org.sauvbusard.app/push');

abstract class _ChannelPushPlatform implements PushPlatform {
  _ChannelPushPlatform() {
    pushChannel.setMethodCallHandler(_onCall);
  }

  final _events = StreamController<PushEvent>.broadcast();

  @override
  Stream<PushEvent> get events => _events.stream;

  Future<void> _onCall(MethodCall call) async {
    final arg = call.arguments;
    switch (call.method) {
      case 'onToken' when arg is String:
        _events.add(PushTokenReceived(arg));
      case 'onTokenError':
        _events.add(PushRegistrationFailed('$arg'));
      case 'onTap' when arg is String:
        _events.add(PushTapped(arg));
    }
  }

  @override
  Future<PushPermission> permission() async =>
      parsePushPermission(await pushChannel.invokeMethod<String>('permission'));

  @override
  Future<PushPermission> requestPermission() async =>
      parsePushPermission(await pushChannel.invokeMethod<String>('requestPermission'));

  @override
  Future<String?> initialRoute() => pushChannel.invokeMethod<String>('initialRoute');

  @override
  Future<void> openSystemSettings() => pushChannel.invokeMethod<void>('openSettings');
}

class ApnsPushPlatform extends _ChannelPushPlatform {
  @override
  String get kind => 'apns';

  @override
  Future<bool> available() async => true;

  @override
  Future<bool> register() async {
    await pushChannel.invokeMethod<void>('register');
    return true;
  }

  @override
  Future<void> unregister() async {}
}

class FcmPushPlatform extends _ChannelPushPlatform {
  @override
  String get kind => 'fcm';

  @override
  Future<bool> available() async => await pushChannel.invokeMethod<bool>('available') ?? false;

  @override
  Future<bool> register() async => await pushChannel.invokeMethod<bool>('register') ?? false;

  @override
  Future<void> unregister() => pushChannel.invokeMethod<void>('unregister');
}
