import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> waitTokenExpired(WidgetTester tester, QaApi api) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (true) {
    if (await api.status(tester, '/api/v1/me') == 401) return;
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('Le jeton d\'accès n\'a pas expiré en 20 s');
    }
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  initBinding();

  testWidgets('P21 Erreurs et cas limites', (tester) async {
    await launchApp(
      tester,
      overrides: [
        locationServiceProvider.overrideWithValue(
          FakeLocationService(permission: LocationPermissionState.denied),
        ),
      ],
    );
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P21.01', 'GPS refusé : + Observation', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(
        tester,
        'capture.gps_denied',
        contains('Position indisponible : choisissez le point sur la carte'),
      );
      expect(await enabled(tester, 'capture.save'), isFalse);
    });

    await qaStep(tester, 'P21.02', 'Choisir le point sur la carte', () async {
      await tapQa(tester, 'capture.location.edit_on_map');
      await waitFor(tester, byQa('location_picker.map'));
      await tapQa(tester, 'location_picker.confirm');
      await waitFor(tester, byQa('capture.screen'));
      await waitFor(tester, byQa('capture.location.summary'));
      expect(await enabled(tester, 'capture.save'), isTrue);
    });

    await qaStep(tester, 'P21.03', 'Effectif 1000 borné à 999', () async {
      await enterQa(tester, 'capture.count', '1000');
      expect(fieldValue(tester, 'capture.count'), '999');
      await expectAbsent(tester, 'capture.validation_error');
      expect(await enabled(tester, 'capture.save'), isTrue);
    });

    await qaStep(tester, 'P21.04', 'Marque alaire de 20 caractères', () async {
      await enterQa(tester, 'capture.count', '1');
      await chooseOption(tester, 'capture.tag_status', 'read');
      await enterQa(tester, 'capture.wing_tag_code', 'ABCDEFGHIJKLMNOPQRST');
      await expectTextIn(tester, 'capture.validation_error', contains('16 caractères maximum'));
    });

    await qaStep(tester, 'P21.05', 'Date de demain', () async {
      await enterQa(tester, 'capture.wing_tag_code', 'R12');
      await tapQa(tester, 'capture.datetime');
      await waitFor(tester, find.text('16'));
      await tester.tap(find.text('16'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 500));
      await expectTextIn(
        tester,
        'capture.validation_error',
        contains('La date ne peut pas être dans le futur'),
      );
      await tapQa(tester, 'capture.close');
      await waitFor(tester, byQa('shell.nav.map'));
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.draft.notice'));
      expect(fieldValue(tester, 'capture.wing_tag_code'), 'R12');
      await tapQa(tester, 'capture.draft.discard');
      await tapQa(tester, 'capture.draft.discard_confirm');
      await waitGone(tester, byQa('capture.draft.notice'));
      await expectTextIn(tester, 'capture.validation_error', isNot(contains('futur')));
      await tapQa(tester, 'capture.close');
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P21.06', 'Jeton d\'accès expiré : Mes saisies reste affiché', () async {
      final api = QaApi();
      await api.login(tester, 'obs_alice');
      await waitTokenExpired(tester, api);
      await tapQa(tester, 'shell.nav.mine');
      await waitFor(tester, byQa('mine.list'));
      expect(byQa('auth.login.screen'), findsNothing);
    });

    await qaStep(tester, 'P21.07', 'Refresh révoqué : Session expirée puis reprise de la synchro', () async {
      fakeLocation(tester).setPermission(LocationPermissionState.granted);
      await setOnline(tester, false);
      final id = await quickCapture(tester);
      await expectPending(tester, 1);
      final refresh = await refreshTokenOf(tester);
      final api = QaApi();
      await api.post(tester, '/api/v1/auth/logout', {'refresh_token': refresh}, authenticated: false);
      await api.login(tester, 'obs_alice');
      await waitTokenExpired(tester, api);
      await setOnline(tester, true);
      final syncNow = byQa('shell.sync_now');
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (byQa('auth.login.screen').evaluate().isEmpty && syncNow.evaluate().isEmpty) {
        if (DateTime.now().isAfter(deadline)) fail('ni écran de connexion ni bouton de synchro');
        await tester.pump(const Duration(milliseconds: 150));
      }
      if (byQa('auth.login.screen').evaluate().isEmpty) {
        try {
          await tapQa(tester, 'shell.sync_now');
        } on Object {
          if (byQa('auth.login.screen').evaluate().isEmpty) rethrow;
        }
      }
      await waitFor(tester, byQa('auth.login.screen'));
      await waitFor(tester, byQa('auth.session_expired'));
      await loginFromLoginScreen(tester, 'obs_alice');
      await waitFor(tester, byQa('shell.nav.map'));
      await expectPending(tester, 0, timeout: const Duration(seconds: 20) * (qaWait().inSeconds ~/ 10));
      final fresh = QaApi();
      await fresh.login(tester, 'obs_alice');
      final server = await observationOnServer(tester, fresh, id);
      expect(server['id'], id);
    });

    await qaStep(tester, 'P21.08', 'Réseau coupé : connexion', () async {
      await logoutViaSettings(tester);
      await setOnline(tester, false);
      await loginFromLoginScreen(tester, 'obs_alice');
      await expectTextIn(tester, 'auth.error', contains('Pas de connexion réseau'));
      await setOnline(tester, true);
      await loginFromLoginScreen(tester, 'obs_alice');
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(tester, 'P21.09', 'Erreur 500 sur /sync/push', () async {
      httpClient(tester).failNext('/sync/push', 500);
      await quickCapture(tester);
      await tapQa(tester, 'shell.sync_now');
      await expectTextIn(tester, 'sync.status', contains('Synchro impossible, nouvel essai plus tard'));
      expect(pendingCount(tester), greaterThan(0));
    });
    qaFinish();
  });
}
