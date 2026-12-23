import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/push/push_controller.dart' show pushPlatformProvider;
import 'package:sauvbusard/core/push/push_platform.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const _devices = '/api/v1/me/push-devices';

void main() {
  initBinding();

  testWidgets('P60 Notifications d\'inscription (app)', (tester) async {
    final push = FakePushPlatform();
    await launchApp(tester, overrides: [pushPlatformProvider.overrideWithValue(push)]);
    final api = QaApi();

    Future<List<dynamic>> devices() async {
      final (status, body) = await api.raw(tester, 'GET', _devices);
      expect(status, 200, reason: 'GET $_devices');
      return body as List<dynamic>;
    }

    Future<void> openSettings() async {
      await tapQa(tester, 'shell.nav.settings');
      await revealQa(tester, 'settings.push');
    }

    await qaStep(tester, 'P60.01', 'Administrateur : ligne des notifications, désactivée', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await loginAs(tester, 'admin_dan');
      await api.login(tester, 'admin_dan');
      await openSettings();
      await expectTextIn(tester, 'settings.push.status', equals('Désactivées'));
      expect(switchValue(tester, 'settings.push.toggle'), isFalse);
    });

    await qaStep(tester, 'P60.02', 'Activer : permission accordée, appareil enregistré', () async {
      await setSwitch(tester, 'settings.push.toggle', true);
      await expectTextIn(tester, 'settings.push.status', startsWith('Activées'));
      final list = await devices();
      expect(list, hasLength(1));
      final device = list.single as Map;
      expect(device['platform'], 'fcm');
      expect(device.containsKey('token'), isFalse);
      expect(push.permissionRequests, 1);
    });

    await qaStep(tester, 'P60.03', 'Toucher la notification ouvre les validations dans l\'app', () async {
      final navigator = externalNavigator(tester);
      final before = navigator.opened.length;
      push.emit(const PushTapped('/inconnu'));
      await settle(tester);
      await expectAbsent(tester, 'admin.validations.screen');
      push.emit(const PushTapped('/admin/accounts?status=pending'));
      await waitFor(tester, byQa('admin.validations.screen'));
      await waitFor(tester, byQa('admin.validations.total'));
      expect(navigator.opened.length, before);
      await goBack(tester);
      await goBack(tester);
      await revealQa(tester, 'settings.push');
    });

    await qaStep(tester, 'P60.04', 'Nouveau jeton : l\'appareil est remplacé', () async {
      final first = ((await devices()).single as Map)['id'];
      push.rotateToken(fakeFcmToken(uniqueRun()));
      await settle(tester);
      final list = await devices();
      expect(list, hasLength(1));
      expect((list.single as Map)['id'], isNot(first));
    });

    await qaStep(tester, 'P60.05', 'Désactiver supprime l\'appareil', () async {
      await setSwitch(tester, 'settings.push.toggle', false);
      await expectTextIn(tester, 'settings.push.status', equals('Désactivées'));
      expect(await devices(), isEmpty);
      expect(push.unregisterCalls, 1);
    });

    await qaStep(tester, 'P60.06', 'Permission refusée : lien vers les réglages', () async {
      push
        ..grant = PushPermission.denied
        ..current = null;
      await setSwitch(tester, 'settings.push.toggle', true);
      await expectTextIn(tester, 'settings.push.status', contains('refusées'));
      await tapQa(tester, 'settings.push.open_settings');
      expect(push.settingsOpened, 1);
      expect(await devices(), isEmpty);
      await setSwitch(tester, 'settings.push.toggle', false);
    });

    await qaStep(tester, 'P60.07', 'Version sans notifications, puis réactivation', () async {
      push
        ..grant = PushPermission.granted
        ..isAvailable = false;
      await tapQa(tester, 'settings.push.toggle');
      await expectTextIn(tester, 'settings.push.status', equals('Notifications indisponibles dans cette version de l\'app.'));
      expect(switchValue(tester, 'settings.push.toggle'), isFalse);
      expect(await devices(), isEmpty);
      push.isAvailable = true;
      await setSwitch(tester, 'settings.push.toggle', true);
      await expectTextIn(tester, 'settings.push.status', startsWith('Activées'));
      expect(await devices(), hasLength(1));
    });

    await qaStep(tester, 'P60.08', 'La déconnexion supprime l\'appareil', () async {
      await tapQa(tester, 'settings.logout');
      await waitFor(tester, byQa('auth.login.screen'));
      expect(await devices(), isEmpty);
    });

    await qaStep(tester, 'P60.09', 'Observateur : pas de ligne, enregistrement refusé', () async {
      await loginAs(tester, 'obs_alice');
      await tapQa(tester, 'shell.nav.settings');
      await revealQa(tester, 'settings.logout');
      await expectAbsent(tester, 'settings.push');
      final alice = QaApi();
      await alice.login(tester, 'obs_alice');
      final (status, body) = await alice.raw(tester, 'POST', _devices, json: {
        'platform': 'fcm',
        'token': fakeFcmToken(uniqueRun()),
      });
      expect(status, 403);
      expect((body as Map)['code'], 'forbidden');
      expect(push.registerCalls, 2);
    });
  });
}
