import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P70 Administration dans l\'app', (tester) async {
    final run = uniqueRun();
    final approved = 'qa_val_ok_$run';
    final rejected = 'qa_val_no_$run';
    final noCard = 'qa_val_nc_$run';
    await launchApp(tester);

    Future<Map<String, dynamic>> adminView(String pseudonym) async {
      final admin = await adminApi(tester);
      final id = await userIdOf(tester, pseudonym);
      return await admin.get(tester, '/api/v1/admin/users/$id') as Map<String, dynamic>;
    }

    Future<void> openAdmin() async {
      await tapQa(tester, 'shell.nav.admin');
      await waitFor(tester, byQa('admin.screen'));
    }

    Future<void> openUser(String listKey, String pseudonym) async {
      final id = await userIdOf(tester, pseudonym);
      await tapQa(tester, '$listKey.$id');
      await waitFor(tester, byQa('admin.user.screen'));
    }

    Future<void> backToAdminHome() async {
      for (var i = 0; i < 6 && byQa('admin.screen').evaluate().isEmpty; i++) {
        await goBack(tester);
      }
    }

    await qaStep(tester, 'P70.01', 'Comptes en attente préparés par l\'API', () async {
      await createAccount(tester, approved, approve: false);
      await createAccount(tester, rejected, approve: false);
      final anonymous = QaApi();
      final (_, reference) = await anonymous.raw(tester, 'GET', '/api/v1/reference', authenticated: false);
      final ref = reference as Map<String, dynamic>;
      final (status, _) = await anonymous.raw(
        tester,
        'POST',
        '/api/v1/auth/register',
        authenticated: false,
        json: {
          'pseudonym': noCard,
          'password': qaPassword,
          ...qaIdentity(noCard),
          'accepted_privacy_policy_version': ref['privacy_policy_version'],
          'accepted_terms_version': ref['terms_version'],
        },
      );
      expect(status, 201);
      expect(((await adminView(approved))['membership_card'] as Map)['state'], 'submitted');
      expect(((await adminView(noCard))['membership_card'] as Map)['state'], 'missing');
    });

    await qaStep(tester, 'P70.02', 'Administrateur sans 2FA : explication, aucune donnée', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await loginAs(tester, 'admin_sans2fa');
      await openAdmin();
      await waitFor(tester, byQa('admin.gate'));
      await expectTextIn(tester, 'admin.gate', contains('Double authentification requise'));
      await expectTextIn(tester, 'admin.gate.action', equals('Activer maintenant'));
      await expectAbsent(tester, 'admin.validations');
      await tapQa(tester, 'shell.nav.settings');
      await logoutViaSettings(tester);
    });

    await qaStep(tester, 'P70.03', 'Observateur : aucun onglet Admin', () async {
      await loginAs(tester, 'obs_alice');
      await waitFor(tester, byQa('shell.nav.map'));
      await expectAbsent(tester, 'shell.nav.admin');
      await tapQa(tester, 'shell.nav.settings');
      await logoutViaSettings(tester);
    });

    await qaStep(tester, 'P70.04', 'Administrateur 2FA : accueil de l\'administration avec le compteur', () async {
      await loginAs(tester, 'admin_dan');
      await openAdmin();
      await waitFor(tester, byQa('admin.validations.count'));
      await expectTextIn(tester, 'admin.validations.count', matches(RegExp(r'^\d+$')));
      await revealQa(tester, 'admin.reports');
      await revealQa(tester, 'admin.users');
      await revealQa(tester, 'admin.messages');
    });

    await qaStep(tester, 'P70.05', 'Validations : comptes en attente et état de la carte', () async {
      await tapQa(tester, 'admin.validations');
      await waitFor(tester, byQa('admin.validations.screen'));
      await expectTextIn(tester, 'admin.validations.total', matches(RegExp(r'\d+ comptes? en attente')));
      for (final name in [approved, rejected, noCard]) {
        await revealQa(tester, 'admin.validations.row.${await userIdOf(tester, name)}');
      }
    });

    await qaStep(tester, 'P70.06', 'Compte sans carte : validation impossible', () async {
      await openUser('admin.validations.row', noCard);
      await expectTextIn(tester, 'admin.user.card', contains('Carte d\'adhérent manquante'));
      await expectTextIn(tester, 'admin.user.approve.blocked', contains('la carte d\'adhérent n\'a pas été envoyée'));
      expect(await enabled(tester, 'admin.user.approve'), isFalse);
      await expectAbsent(tester, 'admin.user.card.view');
      expect((await adminView(noCard))['status'], 'pending');
      await goBack(tester);
    });

    await qaStep(tester, 'P70.07', 'Fiche d\'un compte avec carte : note, état et image', () async {
      await openUser('admin.validations.row', approved);
      await expectTextIn(tester, 'admin.user.status', equals('En attente'));
      await expectTextIn(tester, 'admin.user.identity', contains('Identité'));
      await expectTextIn(tester, 'admin.user.first_name', equals('Prénom : Prénom'));
      await expectTextIn(tester, 'admin.user.last_name', equals('Nom : Fictif'));
      await expectTextIn(tester, 'admin.user.email', equals('E-mail : ${approved.toLowerCase()}@example.test'));
      await expectTextIn(tester, 'admin.user.card', contains('Carte reçue le'));
      await tapQa(tester, 'admin.user.card.view');
      await waitFor(tester, byQa('admin.card.image'));
      await goBack(tester);
      await waitFor(tester, byQa('admin.user.screen'));
    });

    await qaStep(tester, 'P70.08', 'Approuver avec un grade : le compte devient actif et sort de la file', () async {
      await waitFor(tester, byQa('admin.user.approve.grade.observer'));
      expect(isActive(tester, 'admin.user.approve.grade.observer'), isTrue);
      expect(isActive(tester, 'admin.user.approve.grade.confirmed_observer'), isFalse);
      expect(find.text('Application mobile uniquement : saisie terrain, carte communautaire, ses données.'), findsOneWidget);
      await tapQa(tester, 'admin.user.approve.grade.confirmed_observer');
      await tapQa(tester, 'admin.user.approve');
      await expectTextIn(tester, 'admin.user.status', equals('Actif'));
      expect((await adminView(approved))['status'], 'active');
      expect((await adminView(approved))['role'], 'confirmed_observer');
      expect(((await adminView(approved))['membership_card'] as Map)['state'], 'verified');
      await goBack(tester);
      await waitFor(tester, byQa('admin.validations.screen'));
      await waitGone(tester, byQa('admin.validations.row.${await userIdOf(tester, approved)}'));
      final api = QaApi();
      await api.login(tester, approved);
      final (status, _) = await api.raw(tester, 'GET', '/api/v1/observations');
      expect(status, 200);
    });

    await qaStep(tester, 'P70.09', 'Refuser avec un motif', () async {
      await openUser('admin.validations.row', rejected);
      await tapQa(tester, 'admin.user.reject');
      await waitFor(tester, byQa('admin.reason.field'));
      expect(await enabled(tester, 'admin.reason.confirm'), isFalse);
      await enterQa(tester, 'admin.reason.field', 'Carte illisible');
      expect(await enabled(tester, 'admin.reason.confirm'), isTrue);
      await tapQa(tester, 'admin.reason.confirm');
      await expectTextIn(tester, 'admin.user.status', equals('Refusé'));
      final view = await adminView(rejected);
      expect(view['status'], 'rejected');
      expect(view['status_reason'], 'Carte illisible');
      await goBack(tester);
      await waitFor(tester, byQa('admin.validations.screen'));
      await waitGone(tester, byQa('admin.validations.row.${await userIdOf(tester, rejected)}'));
    });

    await qaStep(tester, 'P70.10', 'Utilisateurs : recherche puis suspension avec motif et réactivation', () async {
      await goBack(tester);
      await tapQa(tester, 'admin.users');
      await waitFor(tester, byQa('admin.users.screen'));
      await enterQa(tester, 'admin.users.search', '${approved.toLowerCase()}@example');
      await waitFor(tester, byQa('admin.users.row.${await userIdOf(tester, approved)}'));
      await waitGone(tester, byQa('admin.users.row.${await userIdOf(tester, noCard)}'));
      await openUser('admin.users.row', approved);
      await tapQa(tester, 'admin.user.suspend');
      await waitFor(tester, byQa('admin.reason.field'));
      await enterQa(tester, 'admin.reason.field', 'Test de suspension');
      await tapQa(tester, 'admin.reason.confirm');
      await expectTextIn(tester, 'admin.user.status', equals('Suspendu'));
      expect((await adminView(approved))['status'], 'suspended');
      await tapQa(tester, 'admin.user.reactivate');
      await expectTextIn(tester, 'admin.user.status', equals('Actif'));
      expect((await adminView(approved))['status'], 'active');
    });

    await qaStep(tester, 'P70.11', 'Changer le grade : manageur de données responsable d\'un secteur', () async {
      expect(byQa('admin.role.option.coordinator'), findsNothing);
      await tapQa(tester, 'admin.role.option.data_manager');
      final sectors = await (await adminApi(tester)).get(tester, '/api/v1/sectors') as Map<String, dynamic>;
      final sectorId = (sectors['features'] as List).first['id'] as String;
      await tapQa(tester, 'admin.role.sector.$sectorId');
      await tapQa(tester, 'admin.role.save');
      await expectTextIn(tester, 'admin.user.screen', contains('Manageur de données'));
      final view = await adminView(approved);
      expect(view['role'], 'data_manager');
      expect(view['coordinator_sector_ids'], [sectorId]);
    });

    await qaStep(tester, 'P70.12', 'Retour au grade observateur', () async {
      dismissToast(tester);
      await tester.pump(const Duration(milliseconds: 400));
      await tapQa(tester, 'admin.role.option.observer');
      await tapQa(tester, 'admin.role.save');
      await waitFor(tester, byQa('admin.user.toast'));
      expect((await adminView(approved))['role'], 'observer');
      expect((await adminView(approved))['coordinator_sector_ids'], isEmpty);
    });

    await qaStep(tester, 'P70.13', 'Hors ligne : message clair, puis nouvel essai', () async {
      await goBack(tester);
      await goBack(tester);
      await setOnline(tester, false);
      await tapQa(tester, 'admin.validations');
      await waitFor(tester, byQa('admin.offline'));
      await expectTextIn(tester, 'admin.offline', contains('hors ligne'));
      await setOnline(tester, true);
      await tapQa(tester, 'admin.error.retry');
      await waitFor(tester, byQa('admin.validations.total'));
    });

    await qaStep(tester, 'P70.14', 'Compte propre : aucune action sur soi-même', () async {
      final me = await (await adminApi(tester)).get(tester, '/api/v1/me') as Map<String, dynamic>;
      await goBack(tester);
      await tapQa(tester, 'admin.users');
      await enterQa(tester, 'admin.users.search', 'admin_dan');
      await waitFor(tester, byQa('admin.users.row.${me['id']}'));
      await tapQa(tester, 'admin.users.row.${me['id']}');
      await waitFor(tester, byQa('admin.user.screen'));
      await expectAbsent(tester, 'admin.user.suspend');
      await expectAbsent(tester, 'admin.role.save');
      await backToAdminHome();
    });
    qaFinish();
  });
}
