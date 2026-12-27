import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

const publicPoint = LatLng(48.699, 5.905);

Future<void> sendReport(WidgetTester tester, String reason, {String? comment}) async {
  await waitFor(tester, byQa('report.sheet'));
  await tapQa(tester, 'report.reason.$reason');
  if (comment != null) await enterQa(tester, 'report.comment', comment);
  await tapQa(tester, 'report.submit');
}

void main() {
  initBinding();

  testWidgets('P33 Règles, signalement, masquage', (tester) async {
    final ids = loadIds();
    final pseudonym = 'qa_${uniqueRun()}';
    await launchApp(tester);

    await qaStep(tester, 'P33.01', 'Inscription : règles non cochées', () async {
      await waitFor(tester, byQa('auth.login.screen'));
      await tapQa(tester, 'auth.login.to_register');
      await enterIdentity(tester, pseudonym);
      await enterQa(tester, 'auth.register.pseudonym', pseudonym);
      await enterQa(tester, 'auth.register.password', qaPassword);
      await setSwitch(tester, 'auth.register.consent', true);
      expect(await enabled(tester, 'auth.register.submit'), isFalse);
      await expectTextIn(
        tester,
        'auth.register.rules',
        contains('J\'accepte les règles de la communauté'),
      );
    });

    await qaStep(tester, 'P33.02', 'Lire les règles', () async {
      await tapQa(tester, 'auth.register.rules_link');
      await waitFor(tester, byQa('rules.screen'));
      await expectTextIn(tester, 'rules.version', matches(RegExp(r'\d{4}-\d{2}-\d{2}')));
      await goBack(tester);
      await waitFor(tester, byQa('auth.register.screen'));
    });

    await qaStep(tester, 'P33.03', 'Cocher les règles et créer le compte', () async {
      await setSwitch(tester, 'auth.register.rules', true);
      await revealQa(tester, 'auth.register.card.camera');
      await tapQa(tester, 'auth.register.card.camera');
      await revealQa(tester, 'auth.register.card.preview');
      expect(await enabled(tester, 'auth.register.submit'), isTrue);
      await tapQa(tester, 'auth.register.submit');
      await waitFor(tester, byQa('auth.recovery_codes.screen'));
      await setSwitch(tester, 'auth.recovery_codes.confirm', true);
      await tapQa(tester, 'auth.recovery_codes.continue');
      await waitFor(tester, byQa('pending.status'));
      final api = QaApi();
      await api.login(tester, pseudonym);
      final reference = (await api.raw(tester, 'GET', '/api/v1/reference', authenticated: false)).$2 as Map;
      expect(api.me!['accepted_terms_version'], reference['terms_version']);
    });

    await qaStep(tester, 'P33.04', 'Compte à re-consentir aux règles', () async {
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'obs_regles');
      await waitFor(tester, byQa('terms.screen'));
      expect(byQa('shell.nav.map'), findsNothing);
      await tapQa(tester, 'terms.accept');
      await waitFor(tester, byQa('shell.nav.map'));
    });

    final alice = QaApi();
    await alice.login(tester, 'obs_alice');
    final bruno = QaApi();
    await bruno.login(tester, 'obs_bruno');
    final aliceId = alice.me!['id'] as String;
    final brunoId = bruno.me!['id'] as String;

    await qaStep(tester, 'P33.05', 'Signaler l\'observation : feuille', () async {
      await logoutViaSettings(tester);
      await loginAs(tester, 'obs_alice');
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, publicPoint);
      await tapQa(tester, 'obs_detail.more');
      await tapQa(tester, 'obs_detail.report');
      await waitFor(tester, byQa('report.sheet'));
      for (final reason in ['inappropriate', 'harassment', 'personal_data', 'false_data', 'spam', 'other']) {
        expect(byQa('report.reason.$reason'), findsOneWidget, reason: reason);
      }
      expect(byQa('report.comment'), findsOneWidget);
      expect(await enabled(tester, 'report.submit'), isFalse);
    });

    await qaStep(tester, 'P33.06', 'Motif « Autre » : commentaire obligatoire, 500 caractères', () async {
      await tapQa(tester, 'report.reason.other');
      await tapQa(tester, 'report.submit');
      await expectTextIn(tester, 'report.comment.error', contains('Précisez le motif'));
      await enterQa(tester, 'report.comment', 'x' * 501);
      await expectTextIn(tester, 'report.comment.counter', contains('500/500'));
      await enterQa(tester, 'report.comment', 'Texte fictif de test');
      await tapQa(tester, 'report.submit');
      await waitFor(tester, byQa('report.done'));
      await expectTextIn(
        tester,
        'report.done',
        contains('Signalement envoyé. Un administrateur l\'examinera sous 24 h.'),
      );
      await waitFor(tester, byQa('report.block_too'));
      await tapQa(tester, 'report.close');
    });

    await qaStep(tester, 'P33.07', 'Signaler de nouveau : pas de doublon', () async {
      await tapQa(tester, 'obs_detail.more');
      await tapQa(tester, 'obs_detail.report');
      await sendReport(tester, 'spam');
      await waitFor(tester, byQa('report.done'));
      await tapQa(tester, 'report.close');
      final reports = await alice.get(tester, '/api/v1/me/reports') as Map<String, dynamic>;
      final open = (reports['items'] as List).where(
        (r) => r['target_id'] == ids['OBS_BRUNO_PUBLIC'] && r['status'] == 'open',
      );
      expect(open, hasLength(1));
    });

    await qaStep(tester, 'P33.08', 'Son propre profil : ni signaler ni masquer', () async {
      await goBack(tester);
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.public_profile');
      await waitFor(tester, byQa('profile.screen'));
      await expectAbsent(tester, 'profile.more');
      final (status, body) = await alice.raw(tester, 'POST', '/api/v1/reports', json: {
        'id': uuid4(),
        'target_type': 'user',
        'target_id': aliceId,
        'reason': 'spam',
      });
      expect(status, 422, reason: '$body');
    });

    await qaStep(tester, 'P33.09', 'Signalement hors ligne dans Mes signalements', () async {
      await goBack(tester);
      await tapQa(tester, 'settings.my_reports');
      await waitFor(tester, byQa('reports.screen'));
      await waitFor(tester, byQaPrefix('reports.item.'));
    });

    await qaStep(tester, 'P33.10', 'Photo : signalement hors ligne puis synchro', () async {
      await tapQa(tester, 'shell.nav.map');
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, publicPoint);
      await revealMedia(tester, 'obs_detail.photo.0');
      await setOnline(tester, false);
      await tapQa(tester, 'obs_detail.photo.0');
      await waitFor(tester, byQa('photo_viewer.screen'));
      await tapQa(tester, 'photo_viewer.more');
      await tapQa(tester, 'photo_viewer.report');
      await sendReport(tester, 'inappropriate');
      await waitFor(tester, byQa('report.done'));
      await expectTextIn(tester, 'report.done', contains('Signalement enregistré, envoi à la prochaine synchro'));
      await tapQa(tester, 'report.close');
      await setOnline(tester, true);
      final deadline = DateTime.now().add(qaWait());
      while (true) {
        final reports = await alice.get(tester, '/api/v1/me/reports') as Map<String, dynamic>;
        if ((reports['items'] as List).any((r) => r['target_type'] == 'photo')) break;
        if (DateTime.now().isAfter(deadline)) fail('signalement hors ligne non envoyé');
        await tester.pump(const Duration(milliseconds: 500));
      }
    });

    await qaStep(tester, 'P33.11', 'Signaler une fiche de nid', () async {
      await goBack(tester);
      await tapQa(tester, 'shell.nav.nests');
      await tapQa(tester, 'nests.new');
      await waitFor(tester, byQa('nest_form.screen'));
      await tapQa(tester, 'nest_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      await expectAbsent(tester, 'nest_detail.more');
      await revealQa(tester, 'nest_detail.delete');
      await tapQa(tester, 'shell.nav.map');
      final seen = await pointOnServer(tester, 'obs_alice', '/api/v1/nests/${ids['NEST_BRUNO']}');
      await selectMarkerOnMap(tester, ids['NEST_BRUNO']!, seen, zoom: 16);
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('nest_detail.screen'));
      await tapQa(tester, 'nest_detail.more');
      await tapQa(tester, 'nest_detail.report');
      await sendReport(tester, 'spam');
      await waitFor(tester, byQa('report.done'));
      await tapQa(tester, 'report.done');
    });

    await qaStep(tester, 'P33.12', 'Masquer Bruno depuis son profil', () async {
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, publicPoint);
      await tapQa(tester, 'obs_detail.author');
      await waitFor(tester, byQa('profile.screen'));
      await tapQa(tester, 'profile.more');
      await tapQa(tester, 'profile.block');
      await tapQa(tester, 'block.confirm');
      await waitFor(tester, byQa('profile.blocked'));
      await expectTextIn(tester, 'profile.blocked', contains('Vous avez masqué cet utilisateur'));
      await waitFor(tester, byQa('profile.unblock'));
    });

    await qaStep(tester, 'P33.13', 'Fiches de Bruno masquées', () async {
      await goBack(tester);
      await waitFor(tester, byQa('obs_detail.author_hidden'));
      await expectAbsent(tester, 'obs_detail.notes');
      await expectAbsent(tester, 'obs_detail.photo.0');
      await expectAbsent(tester, 'obs_detail.video.0');
    });

    await qaStep(tester, 'P33.14', 'API : aucune trace pour Bruno', () async {
      final user = await bruno.get(tester, '/api/v1/users/$aliceId') as Map<String, dynamic>;
      expect(user['blocked_by_me'], anyOf(isNull, false));
      final events = await bruno.get(tester, '/api/v1/me/security-events');
      expect(events.toString().toLowerCase(), isNot(contains('block')));
      final obs = await bruno.get(tester, '/api/v1/observations/${ids['OBS_ALICE_1']}') as Map<String, dynamic>;
      expect(obs['author_hidden'], false);
    });

    await qaStep(tester, 'P33.15', 'Second appareil : Bruno masqué aussi', () async {
      final second = QaApi();
      await second.login(tester, 'obs_alice');
      final obs = await second.get(tester, '/api/v1/observations/${ids['OBS_BRUNO_PUBLIC']}') as Map<String, dynamic>;
      expect(obs['author_hidden'], true);
      expect(obs['photos'], isEmpty);
      expect(obs['videos'], isEmpty);
    });

    await qaStep(tester, 'P33.16', 'Utilisateurs masqués : ne plus masquer', () async {
      await goBack(tester);
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.blocked_users');
      await waitFor(tester, byQa('blocked.item.$brunoId'));
      await tapQa(tester, 'blocked.item.$brunoId.unblock');
      await waitFor(tester, byQa('blocked.empty_state'));
      await goBack(tester);
    });

    await qaStep(tester, 'P33.16b', 'Fiche rouverte : auteur de nouveau visible', () async {
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, publicPoint);
      await waitFor(tester, byQa('obs_detail.author'));
      await expectAbsent(tester, 'obs_detail.author_hidden');
    });

    await qaStep(tester, 'P33.17', 'Hors ligne : le masquage est mis en attente puis envoyé', () async {
      if (byQa('obs_detail.author').evaluate().isEmpty) {
        await relaunchApp(tester);
        await waitFor(tester, byQa('shell.nav.map'));
        await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, publicPoint);
      }
      await tapQa(tester, 'obs_detail.author');
      await waitFor(tester, byQa('profile.screen'));
      await setOnline(tester, false);
      await tapQa(tester, 'profile.more');
      await tapQa(tester, 'profile.block');
      await tapQa(tester, 'block.confirm');
      await waitFor(tester, byQa('profile.blocked'));
      Future<List> blocked() async {
        final raw = await alice.get(tester, '/api/v1/me/blocks');
        return raw is List ? raw : (raw as Map)['items'] as List;
      }

      expect(await blocked(), isEmpty);
      await setOnline(tester, true);
      final deadline = DateTime.now().add(qaWait());
      while ((await blocked()).isEmpty) {
        if (DateTime.now().isAfter(deadline)) fail('masquage hors ligne non envoyé');
        await tester.pump(const Duration(milliseconds: 500));
      }
      await tapQa(tester, 'profile.unblock');
      await waitGone(tester, byQa('profile.blocked'));
    });

    await qaStep(tester, 'P33.18', 'API : 21e signalement refusé', () async {
      final page = await alice.get(tester, '/api/v1/observations?limit=100') as Map<String, dynamic>;
      final others = (page['items'] as List)
          .cast<Map<String, dynamic>>()
          .where((o) => o['author_id'] != aliceId)
          .map((o) => o['id'] as String)
          .toList();
      final existing = ((await alice.get(tester, '/api/v1/me/reports') as Map<String, dynamic>)['items'] as List).length;
      var accepted = existing;
      int? limitStatus;
      String? limitCode;
      for (final target in others) {
        final (status, body) = await alice.raw(tester, 'POST', '/api/v1/reports', json: {
          'id': uuid4(),
          'target_type': 'observation',
          'target_id': target,
          'reason': 'spam',
        });
        if (status == 429) {
          limitStatus = status;
          limitCode = (body as Map)['code'] as String?;
          break;
        }
        if (status == 201) accepted++;
      }
      expect(limitStatus, 429);
      expect(limitCode, 'rate_limited');
      expect(accepted, 20);
    });

    await qaStep(tester, 'P33.19', 'Administrateur : pastille de l\'onglet Admin', () async {
      await goBack(tester);
      await logoutViaSettings(tester);
      await loginAs(tester, 'admin_dan');
      await waitFor(tester, byQa('shell.nav.admin.badge'));
      final count = int.parse(RegExp(r'\d+').firstMatch(textIn(tester, 'shell.nav.admin.badge'))!.group(0)!);
      expect(count, greaterThanOrEqualTo(5));
      await expectAbsent(tester, 'admin.reports_banner');
    });

    await qaStep(tester, 'P33.20', 'À propos : version de l\'app et contact publié', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.about');
      await waitFor(tester, byQa('about.screen'));
      await expectTextIn(tester, 'about.version', matches(RegExp(r'Version \S+ \(\d+\)')));
      await expectTextIn(tester, 'about.support_contact', contains('support@example.test'));
    });

    await qaStep(tester, 'P33.21', 'À propos : export du journal de diagnostic', () async {
      final before = fileSaver(tester).saved.length;
      await tapQa(tester, 'about.diagnostic_export');
      await waitFor(tester, byQa('file.saved'));
      expect(fileSaver(tester).saved.length, before + 1);
      expect(fileSaver(tester).saved.last, matches(RegExp(r'^sauvbusard-diagnostic-\d{8}-\d{4}\.txt$')));
      final text = String.fromCharCodes(fileSaver(tester).lastBytes!);
      expect(text, contains('Version :'));
      expect(text, contains('Appareil :'));
    });

    await qaStep(tester, 'P33.22', 'À propos : copie du journal de diagnostic', () async {
      await tapQa(tester, 'about.diagnostic_copy');
      await waitFor(tester, byQa('diagnostic.copied'));
    });
    qaFinish();
  });
}
