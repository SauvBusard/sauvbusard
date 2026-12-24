import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:in_app_update/in_app_update.dart';

import '../device/providers.dart';

const _immediatePriority = 4;

abstract class InAppUpdater {
  Future<bool> download();

  Future<void> complete();
}

class PlayInAppUpdater implements InAppUpdater {
  const PlayInAppUpdater();

  @override
  Future<bool> download() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return false;
    final info = await InAppUpdate.checkForUpdate();
    if (info.installStatus == InstallStatus.downloaded) return true;
    if (info.updateAvailability != UpdateAvailability.updateAvailable) {
      return false;
    }
    if (info.updatePriority >= _immediatePriority &&
        info.immediateUpdateAllowed) {
      await InAppUpdate.performImmediateUpdate();
      return false;
    }
    if (!info.flexibleUpdateAllowed) return false;
    final done = Completer<bool>();
    final sub = InAppUpdate.installUpdateListener.listen((status) {
      if (done.isCompleted) return;
      if (status == InstallStatus.downloaded) done.complete(true);
      if (status == InstallStatus.failed || status == InstallStatus.canceled) {
        done.complete(false);
      }
    });
    try {
      final accepted = await InAppUpdate.startFlexibleUpdate();
      if (accepted != AppUpdateResult.success) return false;
      return await done.future;
    } finally {
      await sub.cancel();
    }
  }

  @override
  Future<void> complete() => InAppUpdate.completeFlexibleUpdate();
}

class NoInAppUpdater implements InAppUpdater {
  const NoInAppUpdater();

  @override
  Future<bool> download() async => false;

  @override
  Future<void> complete() async {}
}

final inAppUpdaterProvider = Provider<InAppUpdater>((ref) {
  if (ref.watch(appConfigProvider).fakeDevice) return const NoInAppUpdater();
  return const PlayInAppUpdater();
});

class AppUpdateController extends Notifier<bool> {
  bool _started = false;

  @override
  bool build() => false;

  Future<void> check() async {
    if (_started) return;
    _started = true;
    try {
      state = await ref.read(inAppUpdaterProvider).download();
    } catch (_) {
      state = false;
    }
  }

  Future<void> restart() async {
    try {
      await ref.read(inAppUpdaterProvider).complete();
    } catch (_) {
      state = false;
    }
  }

  void dismiss() => state = false;
}

final appUpdateReadyProvider = NotifierProvider<AppUpdateController, bool>(
  AppUpdateController.new,
);
