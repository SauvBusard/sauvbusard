import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/bootstrap.dart';
import 'package:sauvbusard/core/push/push_controller.dart';
import 'package:sauvbusard/core/push/push_platform.dart';
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart' show onboardingPromptsProvider;

import 'support/harness.dart';
import 'support/qa_step.dart';

const _dir = String.fromEnvironment('PUSHSIM_DIR');
const _apnsConfigured = bool.fromEnvironment('PUSHSIM_APNS');
const _routeTimeout = Duration(seconds: 90);
const _slow = Duration(seconds: 90);

void _log(String line) {
  debugPrint('PUSHSIM $line');
  if (_dir.isEmpty) return;
  File('$_dir/dart.log').writeAsStringSync('$line\n', mode: FileMode.append);
}

void _mark(String name, String content) {
  _log('$name $content');
  if (_dir.isEmpty) return;
  File('$_dir/$name').writeAsStringSync(content);
}

Future<void> _launch(WidgetTester tester) async {
  qaCaptureFrameworkErrors();
  await runBusard(
    config: const AppConfig(apiBaseUrl: String.fromEnvironment('BUSARD_API_URL')),
    overrides: [onboardingPromptsProvider.overrideWithValue(false)],
  );
  await tester.pump(const Duration(milliseconds: 200));
}

Future<void> _toMap(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    if (byQa('shell.nav.map').evaluate().isNotEmpty) {
      await tapQa(tester, 'shell.nav.map');
      return;
    }
    if (byQa('shell.back').evaluate().isEmpty) {
      await tester.pump(const Duration(milliseconds: 300));
      continue;
    }
    await goBack(tester);
  }
  throw TestFailure('Retour à la carte impossible');
}

const _finalStates = {
  PushStatus.active,
  PushStatus.failed,
  PushStatus.permissionDenied,
  PushStatus.unavailable,
  PushStatus.limitReached,
};

void main() {
  initBinding();

  testWidgets(
    'IOSPUSH Notifications sur simulateur iPhone',
    timeout: const Timeout(Duration(minutes: 18)),
    (tester) async {
      expect(Platform.isIOS, isTrue);
      expect(_dir, isNotEmpty, reason: 'PUSHSIM_DIR');
      Directory(_dir).createSync(recursive: true);
      _mark('dart-hello', DateTime.now().toUtc().toIso8601String());

      await _launch(tester);
      final ready = File('$_dir/server-ready');
      final serverDeadline = DateTime.now().add(const Duration(minutes: 6));
      while (!ready.existsSync() && DateTime.now().isBefore(serverDeadline)) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(ready.existsSync(), isTrue, reason: 'serveur local');
      final platform = readProvider(tester, pushPlatformProvider)!;
      expect(platform.kind, 'apns');
      var tokenError = '';
      final sub = platform.events.listen((event) {
        switch (event) {
          case PushTokenReceived(:final token):
            _log('token-received prefix=${token.substring(0, 8)} length=${token.length}');
          case PushRegistrationFailed(:final reason):
            tokenError = reason;
            _log('token-error $reason');
          case PushTapped(:final route):
            _log('tapped $route');
        }
      });
      addTearDown(sub.cancel);
      final api = QaApi();

      await qaStep(tester, 'IOSPUSH.01', 'Jeton APNs réel : permission, register, POST /me/push-devices', () async {
        await waitFor(tester, byQa('auth.login.screen'), timeout: _slow);
        await loginFromLoginScreen(tester, 'admin_dan');
        _log('login-submitted');
        await waitFor(tester, byQa('auth.mfa.screen'), timeout: _slow);
        await enterQa(tester, 'auth.mfa.code', await nextTotp(tester, qaTotpSecrets['admin_dan']!));
        await waitFor(tester, byQa('shell.nav.map'), timeout: _slow);
        _log('logged-in');
        await api.login(tester, 'admin_dan');
        await waitFor(tester, byQa('shell.push_invite'), timeout: _slow);
        await tapQa(tester, 'shell.push_invite.enable');
        final deadline = DateTime.now().add(const Duration(seconds: 100));
        var status = readProvider(tester, pushControllerProvider).status;
        while (!_finalStates.contains(status) && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 200));
          status = readProvider(tester, pushControllerProvider).status;
        }
        _log('controller-status ${status.name}');
        final granted = await tester.runAsync(platform.permission);
        _log('permission ${granted?.name}');
        expect(granted, PushPermission.granted, reason: 'la permission système n\'a pas été accordée');
        expect(status, isNot(PushStatus.permissionDenied), reason: 'la permission système n\'a pas été accordée');
        if (status == PushStatus.active) {
          final (code, body) = await api.raw(tester, 'GET', '/api/v1/me/push-devices');
          expect(code, 200);
          final devices = body as List<dynamic>;
          expect(devices, hasLength(1));
          expect((devices.single as Map)['platform'], 'apns');
          _mark('token-status', 'registered');
        } else if (tokenError.isNotEmpty) {
          _mark('token-status', 'token-error: $tokenError');
        } else if (status == PushStatus.registering || status == PushStatus.off) {
          _mark('token-status', 'timeout: aucun jeton ni erreur en 100 s');
        } else {
          fail('état inattendu ${status.name} sans erreur de jeton');
        }
      });

      Future<void> phase(String name, String info, Future<void> Function() expectRoute) async {
        await _toMap(tester);
        for (final f in ['ready-$name', 'route-$name']) {
          final file = File('$_dir/$f');
          if (file.existsSync()) file.deleteSync();
        }
        _mark('ready-$name', info);
        await expectRoute();
        _mark('route-$name', 'ok');
      }

      await qaStep(tester, 'IOSPUSH.02', 'Notification d\'inscription : bannière au premier plan, appui, écran des validations', () async {
        await phase('registration', '{}', () async {
          await waitFor(tester, byQa('admin.validations.screen'), timeout: _routeTimeout);
        });
      });

      await qaStep(tester, 'IOSPUSH.03', 'Message d\'administrateur : appui, écran du message', () async {
        final admin = await adminApi(tester);
        final id = uuid4();
        final title = 'Message iOS ${uniqueRun()}';
        final body = 'Texte du message $title';
        final (status, _) = await admin.raw(tester, 'POST', '/api/v1/admin/notifications', json: {
          'id': id,
          'title': title,
          'body': body,
          'audience': 'grades',
          'grades': ['confirmed_observer'],
        });
        expect(status, 202);
        await phase('message', jsonEncode({'id': id, 'title': title, 'body': body}), () async {
          await waitFor(tester, byQa('message.screen'), timeout: _routeTimeout);
          await expectTextIn(tester, 'message.title', equals(title));
        });
      });

      await qaStep(tester, 'IOSPUSH.04', 'Notification de test : appui, réglages', () async {
        await phase('test', '{}', () async {
          await waitFor(tester, byQa('settings.notifications'), timeout: _routeTimeout);
        });
      });

      if (_apnsConfigured) {
        await qaStep(tester, 'IOSPUSH.05', 'Envoi réel par APNs (sandbox) : POST /me/push-devices/test', () async {
          if (File('$_dir/token-status').readAsStringSync() != 'registered') {
            _log('apns-delivery skipped: no token');
            return;
          }
          final (status, body) = await api.raw(tester, 'POST', '/api/v1/me/push-devices/test');
          _log('apns-delivery http=$status body=${jsonEncode(body)}');
          expect(status, 200);
          final results = (body as Map)['results'] as List<dynamic>;
          expect(results, isNotEmpty);
          expect((results.first as Map)['outcome'], 'delivered');
          _mark('apns-delivery', 'delivered');
        });
      } else {
        _log('apns-delivery skipped: no APNs secrets');
      }

      _mark('dart-done', 'done');
      qaFinish();
    },
  );
}
