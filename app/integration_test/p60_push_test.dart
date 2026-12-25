import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/push/push_controller.dart' show pushPlatformProvider;
import 'package:sauvbusard/core/push/push_platform.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const _devices = '/api/v1/me/push-devices';
const _preferences = '/api/v1/me/notification-preferences';

void main() {
  initBinding();

  testWidgets('P60 Notifications (app)', (tester) async {
    final push = FakePushPlatform();
    await launchApp(tester, overrides: [pushPlatformProvider.overrideWithValue(push)]);
    final api = QaApi();
    String? messageId;

    Future<List<dynamic>> devices() async {
      final (status, body) = await api.raw(tester, 'GET', _devices);
      expect(status, 200, reason: 'GET $_devices');
      return body as List<dynamic>;
    }

    Future<Map<dynamic, dynamic>> preferences() async {
      final (status, body) = await api.raw(tester, 'GET', _preferences);
      expect(status, 200, reason: 'GET $_preferences');
      return body as Map<dynamic, dynamic>;
    }

    Future<void> openSettings() async {
      await tapQa(tester, 'shell.nav.settings');
      await revealQa(tester, 'settings.notifications');
    }

    await qaStep(tester, 'P60.01', 'Administrateur : carte d\'invitation, puis groupe Notifications', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await loginAs(tester, 'admin_dan');
      await api.login(tester, 'admin_dan');
      await waitFor(tester, byQa('shell.push_invite'));
      expect(push.permissionRequests, 0);
      expect(await devices(), isEmpty);
      await openSettings();
      await expectTextIn(tester, 'settings.push.status', equals('Désactivées'));
      expect(switchValue(tester, 'settings.push.toggle'), isFalse);
      await expectAbsent(tester, 'settings.notifications.kind.messages');
      await goBack(tester);
    });

    await qaStep(tester, 'P60.02', 'Activer depuis la carte d\'invitation', () async {
      await waitFor(tester, byQa('shell.push_invite'));
      await tapQa(tester, 'shell.push_invite.enable');
      await expectAbsent(tester, 'shell.push_invite');
      expect(push.permissionRequests, 1);
      await openSettings();
      await expectTextIn(tester, 'settings.push.status', startsWith('Activées'));
      final list = await devices();
      expect(list, hasLength(1));
      final device = list.single as Map;
      expect(device['platform'], 'fcm');
      expect(device.containsKey('token'), isFalse);
    });

    await qaStep(tester, 'P60.03', 'Réglages par type : inscriptions et messages', () async {
      await revealQa(tester, 'settings.notifications.kind.messages');
      expect(switchValue(tester, 'settings.notifications.kind.registrations'), isTrue);
      expect(switchValue(tester, 'settings.notifications.kind.messages'), isTrue);
      await setSwitch(tester, 'settings.notifications.kind.registrations', false);
      await expectAbsent(tester, 'settings.notifications.kinds.error');
      expect((await preferences())['registrations'], isFalse);
      expect((await preferences())['messages'], isTrue);
      await setSwitch(tester, 'settings.notifications.kind.registrations', true);
      expect((await preferences())['registrations'], isTrue);
    });

    await qaStep(tester, 'P60.04', 'Notification de test : le serveur QA n\'a pas de service push', () async {
      await tapQa(tester, 'settings.notifications.test');
      await expectTextIn(tester, 'settings.notifications.test.result', contains('pas configuré'));
      expect(await devices(), hasLength(1));
    });

    await qaStep(tester, 'P60.05', 'Toucher une notification ouvre l\'écran prévu dans l\'app', () async {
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
      await revealQa(tester, 'settings.notifications');
    });

    await qaStep(tester, 'P60.06', 'Nouveau jeton : l\'appareil est remplacé', () async {
      final first = ((await devices()).single as Map)['id'];
      push.rotateToken(fakeFcmToken(uniqueRun()));
      await settle(tester);
      final list = await devices();
      expect(list, hasLength(1));
      expect((list.single as Map)['id'], isNot(first));
    });

    await qaStep(tester, 'P60.07', 'Désactiver supprime l\'appareil', () async {
      await revealQa(tester, 'settings.push.toggle');
      await setSwitch(tester, 'settings.push.toggle', false);
      await expectTextIn(tester, 'settings.push.status', equals('Désactivées'));
      expect(await devices(), isEmpty);
      expect(push.unregisterCalls, 1);
      await expectAbsent(tester, 'settings.notifications.kind.messages');
    });

    await qaStep(tester, 'P60.08', 'Permission refusée : lien vers les réglages', () async {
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

    await qaStep(tester, 'P60.09', 'Version sans notifications, puis réactivation', () async {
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

    await qaStep(tester, 'P60.10', 'Observateur confirmé : Non merci, puis activer depuis Réglages', () async {
      final requests = push.permissionRequests;
      await logoutViaSettings(tester);
      await loginAs(tester, 'obs_alice');
      await waitFor(tester, byQa('shell.push_invite'));
      await tapQa(tester, 'shell.push_invite.dismiss');
      await expectAbsent(tester, 'shell.push_invite');
      expect(push.permissionRequests, requests);
      await openSettings();
      await setSwitch(tester, 'settings.push.toggle', true);
      await expectTextIn(tester, 'settings.push.status', startsWith('Activées'));
      await revealQa(tester, 'settings.notifications.kind.messages');
      await expectAbsent(tester, 'settings.notifications.kind.registrations');
      final alice = QaApi();
      await alice.login(tester, 'obs_alice');
      final (status, list) = await alice.raw(tester, 'GET', _devices);
      expect(status, 200);
      expect(list as List<dynamic>, hasLength(1));
      final (prefStatus, prefs) = await alice.raw(tester, 'GET', _preferences);
      expect(prefStatus, 200);
      expect((prefs as Map).containsKey('registrations'), isFalse);
      await revealQa(tester, 'settings.notifications.messages');
      await tapQa(tester, 'settings.notifications.messages');
      await waitFor(tester, byQa('messages.empty'));
      await goBack(tester);
    });

    await qaStep(tester, 'P60.11', 'Toucher une notification de message ouvre le message', () async {
      final admin = await adminApi(tester);
      final id = uuid4();
      final title = 'QA message ${uniqueRun()}';
      final (status, _) = await admin.raw(tester, 'POST', '/api/v1/admin/notifications', json: {
        'id': id,
        'title': title,
        'body': 'Texte du message $title',
        'audience': 'grades',
        'grades': ['confirmed_observer'],
      });
      expect(status, 202);
      messageId = id;
      push.emit(PushTapped('/messages/$id'));
      await waitFor(tester, byQa('message.screen'));
      await expectTextIn(tester, 'message.title', equals(title));
      await expectTextIn(tester, 'message.body', startsWith('Texte du message'));
      push.emit(const PushTapped('/settings'));
      await waitFor(tester, byQa('settings.notifications'));
    });

    await qaStep(tester, 'P60.12', 'Messages reçus, puis déconnexion qui supprime l\'appareil', () async {
      await revealQa(tester, 'settings.notifications.messages');
      await tapQa(tester, 'settings.notifications.messages');
      await waitFor(tester, byQa('messages.screen'));
      await revealQa(tester, 'messages.row.$messageId');
      await tapQa(tester, 'messages.row.$messageId');
      await waitFor(tester, byQa('message.screen'));
      await goBack(tester);
      await goBack(tester);
      await tapQa(tester, 'settings.logout');
      await waitFor(tester, byQa('auth.login.screen'));
      final alice = QaApi();
      await alice.login(tester, 'obs_alice');
      final (status, list) = await alice.raw(tester, 'GET', _devices);
      expect(status, 200);
      expect(list as List<dynamic>, isEmpty);
    });
  });
}
