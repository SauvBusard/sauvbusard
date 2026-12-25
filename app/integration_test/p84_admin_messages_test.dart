import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/push/push_controller.dart' show pushPlatformProvider;
import 'package:sauvbusard/core/push/push_platform.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P84 Messages aux membres (app)', (tester) async {
    final run = uniqueRun();
    final title = 'QA rappel $run';
    final body = 'Message de test $run : pensez à saisir vos observations.';
    final push = FakePushPlatform();
    await launchApp(tester, overrides: [pushPlatformProvider.overrideWithValue(push)]);
    String? messageId;

    Future<void> compose(String messageTitle, String messageBody) async {
      await enterQa(tester, 'admin.messages.form.title', messageTitle);
      await enterQa(tester, 'admin.messages.form.body', messageBody);
    }

    await qaStep(tester, 'P84.01', 'Administrateur 2FA : entrée Messages aux membres', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await loginAs(tester, 'admin_dan');
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.admin');
      await waitFor(tester, byQa('admin.screen'));
      await tapQa(tester, 'admin.messages');
      await waitFor(tester, byQa('admin.messages.screen'));
      await revealQa(tester, 'admin.messages.empty');
      await revealQa(tester, 'admin.messages.new');
    });

    await qaStep(tester, 'P84.02', 'Formulaire : consigne, public par défaut, aperçu inactif', () async {
      await tapQa(tester, 'admin.messages.new');
      await waitFor(tester, byQa('admin.messages.form.title'));
      await expectTextIn(tester, 'admin.messages.form.hint', contains('Pas de donnée personnelle'));
      expect(switchValue(tester, 'admin.messages.form.audience.all'), isTrue);
      expect(isEnabled(tester, 'admin.messages.form.preview'), isFalse);
      await enterQa(tester, 'admin.messages.form.title', title);
      expect(isEnabled(tester, 'admin.messages.form.preview'), isFalse);
    });

    await qaStep(tester, 'P84.03', 'Public : un seul grade, observateur confirmé', () async {
      await revealQa(tester, 'admin.messages.form.audience.admin');
      await revealQa(tester, 'admin.messages.form.audience.data_manager');
      await revealQa(tester, 'admin.messages.form.audience.observer');
      await setSwitch(tester, 'admin.messages.form.audience.confirmed_observer', true);
      expect(switchValue(tester, 'admin.messages.form.audience.all'), isFalse);
    });

    await qaStep(tester, 'P84.04', 'Aperçu : comptes et appareils, Annuler n\'envoie rien', () async {
      await compose(title, body);
      await tapQa(tester, 'admin.messages.form.preview');
      await waitFor(tester, byQa('admin.messages.preview.sheet'));
      await expectTextIn(
        tester,
        'admin.messages.preview.counts',
        matches(RegExp(r'\d+ comptes \(\d+ appareils\)')),
      );
      await tapQa(tester, 'admin.messages.preview.cancel');
      await expectAbsent(tester, 'admin.messages.preview.sheet');
      final admin = await adminApi(tester);
      final page = await admin.get(tester, '/api/v1/admin/notifications?limit=50') as Map<String, dynamic>;
      expect([for (final m in page['items'] as List<dynamic>) (m as Map)['title']], isNot(contains(title)));
    });

    await qaStep(tester, 'P84.05', 'Envoyer : retour à l\'historique avec le message', () async {
      await tapQa(tester, 'admin.messages.form.preview');
      await waitFor(tester, byQa('admin.messages.preview.sheet'));
      await tapQa(tester, 'admin.messages.preview.send');
      await waitFor(tester, byQa('admin.messages.new'));
      final admin = await adminApi(tester);
      final page = await admin.get(tester, '/api/v1/admin/notifications?limit=50') as Map<String, dynamic>;
      final row = (page['items'] as List<dynamic>)
          .cast<Map<String, dynamic>>()
          .firstWhere((m) => m['title'] == title);
      messageId = row['id'] as String;
      expect(row['audience'], 'grades');
      expect(row['grades'], ['confirmed_observer']);
      await waitFor(tester, byQa('admin.messages.row.$messageId'));
      await expectTextIn(
        tester,
        'admin.messages.row.$messageId.counts',
        matches(RegExp(r'\d+ comptes, \d+ appareils visés, \d+ remis, \d+ en échec')),
      );
    });

    await qaStep(tester, 'P84.06', 'Renvoyer le même message : refusé', () async {
      await tapQa(tester, 'admin.messages.new');
      await waitFor(tester, byQa('admin.messages.form.title'));
      await compose(title, body);
      await setSwitch(tester, 'admin.messages.form.audience.confirmed_observer', true);
      await tapQa(tester, 'admin.messages.form.preview');
      await waitFor(tester, byQa('admin.messages.preview.sheet'));
      await tapQa(tester, 'admin.messages.preview.send');
      await waitFor(tester, byQa('admin.messages.error'));
      await expectTextIn(tester, 'admin.messages.error', contains('déjà été envoyé'));
      await goBack(tester);
      await waitFor(tester, byQa('admin.messages.new'));
      final admin = await adminApi(tester);
      final page = await admin.get(tester, '/api/v1/admin/notifications?limit=50') as Map<String, dynamic>;
      expect([for (final m in page['items'] as List<dynamic>) (m as Map)['title']].where((x) => x == title), hasLength(1));
    });

    await qaStep(tester, 'P84.07', 'Un membre du public lit le message, par la liste et par la notification', () async {
      await logoutViaSettings(tester);
      await loginAs(tester, 'obs_alice');
      await tapQa(tester, 'shell.nav.settings');
      await revealQa(tester, 'settings.notifications.messages');
      await tapQa(tester, 'settings.notifications.messages');
      await waitFor(tester, byQa('messages.screen'));
      await revealQa(tester, 'messages.row.$messageId');
      await tapQa(tester, 'messages.row.$messageId');
      await waitFor(tester, byQa('message.screen'));
      await expectTextIn(tester, 'message.title', equals(title));
      await expectTextIn(tester, 'message.body', equals(body));
      await goBack(tester);
      await goBack(tester);
      push.emit(PushTapped('/messages/$messageId'));
      await waitFor(tester, byQa('message.screen'));
      await expectTextIn(tester, 'message.title', equals(title));
    });
  });
}
