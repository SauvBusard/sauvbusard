import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> deleteAccount(WidgetTester tester, String mode, String password) async {
  await tapQa(tester, 'shell.nav.settings');
  await tapQa(tester, 'settings.delete_account');
  await waitFor(tester, byQa('delete.screen'));
  await tapQa(tester, mode);
  await setSwitch(tester, 'delete.immediate', true);
  await enterQa(tester, 'delete.password', password);
  await tapQa(tester, 'delete.confirm');
  await tapQa(tester, 'delete.confirm_dialog.confirm');
}

void main() {
  initBinding();

  testWidgets('P19 Suppression de compte', (tester) async {
    final ids = loadIds();
    final dataset = jsonDecode(File('${Directory.current.path}/../qa/seed/dataset.json').readAsStringSync()) as Map<String, dynamic>;
    final partant1 = (dataset['observations'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((o) => o['id'] == ids['OBS_PARTANT_1']);
    await launchApp(tester);
    await loginAs(tester, 'obs_partant');

    await qaStep(tester, 'P19.01', 'Réglages : Supprimer mon compte', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.delete_account');
      await waitFor(tester, byQa('delete.screen'));
      await revealQa(tester, 'delete.mode.anonymise');
      await revealQa(tester, 'delete.mode.delete');
    });

    await qaStep(tester, 'P19.02', 'Mauvais mot de passe', () async {
      await tapQa(tester, 'delete.mode.anonymise');
      await setSwitch(tester, 'delete.immediate', true);
      await enterQa(tester, 'delete.password', 'mauvais-mdp-123');
      await tapQa(tester, 'delete.confirm');
      await tapQa(tester, 'delete.confirm_dialog.confirm');
      await expectTextIn(tester, 'delete.error', contains('Mot de passe incorrect'));
    });

    await qaStep(tester, 'P19.03', 'Bon mot de passe', () async {
      await enterQa(tester, 'delete.password', qaPassword);
      await tapQa(tester, 'delete.confirm');
      await tapQa(tester, 'delete.confirm_dialog.confirm');
      await waitFor(tester, byQa('auth.login.screen'));
      await expectTextIn(tester, 'auth.account_deleted', contains('Compte supprimé'));
    });

    await qaStep(tester, 'P19.04', 'Se reconnecter avec ce compte', () async {
      await loginFromLoginScreen(tester, 'obs_partant');
      await expectTextIn(tester, 'auth.error', contains('Pseudonyme ou mot de passe incorrect'));
    });

    await qaStep(tester, 'P19.05', 'Alice ouvre une ancienne observation de obs_partant', () async {
      await enterQa(tester, 'auth.login.email', 'obs_alice');
      await enterQa(tester, 'auth.login.password', qaPassword);
      await tapQa(tester, 'auth.login.submit');
      await waitFor(tester, byQa('shell.nav.map'));
      await openObservationFromMap(
        tester,
        ids['OBS_PARTANT_1']!,
        LatLng((partant1['lat'] as num).toDouble(), (partant1['lon'] as num).toDouble()),
        zoom: 14,
      );
      await expectTextIn(tester, 'obs_detail.author', contains('Utilisateur supprimé'));
      await tester.tap(byQa('obs_detail.author'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(byQa('profile.screen'), findsNothing);
    });

    await qaStep(tester, 'P19.06', 'obs_partant2 : supprimer aussi mes observations', () async {
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'obs_partant2');
      await waitFor(tester, byQa('shell.nav.map'));
      await deleteAccount(tester, 'delete.mode.delete', qaPassword);
      await waitFor(tester, byQa('auth.login.screen'));
      await expectTextIn(tester, 'auth.account_deleted', contains('Compte supprimé'));
      final api = QaApi();
      await api.login(tester, 'obs_alice');
      try {
        await api.get(tester, '/api/v1/observations/${ids['OBS_PARTANT2_1']}');
        fail('observation de obs_partant2 encore présente');
      } on TestFailure catch (e) {
        expect(e.message, contains('404'));
      }
      final page = await api.get(tester, '/api/v1/observations?author_id=${ids['USER_PARTANT2']}') as Map<String, dynamic>;
      expect(page['items'], isEmpty);
    });
    qaFinish();
  });
}
