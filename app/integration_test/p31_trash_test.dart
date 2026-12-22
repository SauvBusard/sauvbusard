import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:sauvbusard/core/ui/ui.dart' show SbButton;

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<String> newSyncedObservation(
  WidgetTester tester, {
  bool withPhoto = false,
}) async {
  final before = await localObservationIds(tester);
  await waitToastGone(tester);
  await tapQa(tester, 'capture.fab');
  await waitFor(tester, byQa('capture.location.summary'));
  if (withPhoto) {
    await tapQa(tester, 'capture.photo.add');
    await tapQa(tester, 'capture.photo.source.gallery');
    await waitFor(tester, byQa('photo_editor.screen'));
    await waitGone(tester, find.text('Traitement de la photo…'));
    await tapQa(tester, 'photo_editor.done_bar');
    await waitFor(tester, byQa('capture.photo.thumb.0'));
  }
  await tapQa(tester, 'capture.save');
  await waitFor(tester, byQa('capture.saved'));
  final id = await newObservationId(tester, before);
  await waitToastGone(tester);
  await expectPending(tester, 0, timeout: const Duration(seconds: 30));
  return id;
}

Future<void> deleteFromDetail(WidgetTester tester, String id) async {
  await tapQa(tester, 'shell.nav.mine');
  await tapQa(tester, 'mine.item.$id');
  await waitFor(tester, byQa('obs_detail.screen'));
  await tapQa(tester, 'obs_detail.delete');
  tick(tester);
  await tapQa(tester, 'obs_detail.delete.confirm');
  await waitGone(tester, byQa('mine.item.$id'));
}

Future<void> openTrash(WidgetTester tester) async {
  await tapQa(tester, 'shell.nav.settings');
  await tapQa(tester, 'settings.trash');
  await waitFor(tester, byQa('trash.screen'));
}

void main() {
  initBinding();

  testWidgets('P31 Corbeille', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final alice = QaApi();
    await alice.login(tester, 'obs_alice');
    final bruno = QaApi();
    await bruno.login(tester, 'obs_bruno');
    late String first;

    await qaStep(
      tester,
      'P31.01',
      'Supprimer une saisie : message avec « Annuler »',
      () async {
        first = await newSyncedObservation(tester);
        await tapQa(tester, 'shell.nav.mine');
        await tapQa(tester, 'mine.item.$first');
        await waitFor(tester, byQa('obs_detail.screen'));
        await tapQa(tester, 'obs_detail.delete');
        tick(tester);
        await tapQa(tester, 'obs_detail.delete.confirm');
        await waitGone(tester, byQa('mine.item.$first'));
        await waitFor(tester, byQa('trash.undo'));
        expect(
          find.descendant(
            of: find.byType(SnackBar),
            matching: find.text('Observation mise à la corbeille'),
          ),
          findsOneWidget,
        );
      },
    );

    await qaStep(tester, 'P31.02', 'Annuler la suppression', () async {
      tick(tester);
      await tapToastAction(tester, 'trash.undo');
      await revealQa(tester, 'mine.item.$first');
    });

    await qaStep(
      tester,
      'P31.02b',
      'Supprimer de nouveau après annulation',
      () async {
        await tapQa(tester, 'mine.item.$first');
        await waitFor(tester, byQa('obs_detail.screen'));
        await tapQa(tester, 'obs_detail.delete');
        tick(tester);
        await tapQa(tester, 'obs_detail.delete.confirm');
        await waitGone(tester, byQa('mine.item.$first'));
        await expectPending(tester, 0, timeout: const Duration(seconds: 30));
        final (status, _) = await bruno.raw(
          tester,
          'GET',
          '/api/v1/observations/$first',
        );
        expect(status, 404);
      },
    );

    await qaStep(tester, 'P31.03', 'Corbeille : élément et délai', () async {
      await waitToastGone(tester);
      await openTrash(tester);
      await waitFor(tester, byQa('trash.item.$first'));
      await expectTextIn(
        tester,
        'trash.item.$first.days_left',
        matches(RegExp(r'Effacement définitif dans \d+ jours')),
      );
    });

    await qaStep(
      tester,
      'P31.04',
      'API : masquée aux autres, absente des exports',
      () async {
        final (status, _) = await bruno.raw(
          tester,
          'GET',
          '/api/v1/observations/$first',
        );
        expect(status, 404);
        final csv = await bruno.send(
          tester,
          'GET',
          '/api/v1/exports/observations.csv',
        );
        expect(String.fromCharCodes(csv.bytes), isNot(contains(first)));
        final geo = await bruno.send(
          tester,
          'GET',
          '/api/v1/exports/observations.geojson',
        );
        expect(String.fromCharCodes(geo.bytes), isNot(contains(first)));
      },
    );

    await qaStep(tester, 'P31.05', 'Restaurer', () async {
      await tapQa(tester, 'trash.item.$first.restore');
      await waitGone(tester, byQa('trash.item.$first'));
      await goBack(tester);
      await tapQa(tester, 'shell.nav.mine');
      await revealQa(tester, 'mine.item.$first');
      final obs = await alice.get(
        tester,
        '/api/v1/observations/$first',
      ) as Map<String, dynamic>;
      expect(obs['deleted_at'], isNull);
    });

    late String withPhoto;
    late String photoId;
    await qaStep(
      tester,
      'P31.06',
      'Photo supprimée puis effacée définitivement',
      () async {
        withPhoto = await newSyncedObservation(tester, withPhoto: true);
        final deadline = DateTime.now().add(const Duration(seconds: 60));
        var photos = <dynamic>[];
        while (photos.isEmpty && DateTime.now().isBefore(deadline)) {
          final obs = await alice.get(
            tester,
            '/api/v1/observations/$withPhoto',
          ) as Map<String, dynamic>;
          photos = obs['photos'] as List;
          if (photos.isEmpty) {
            await tester.pump(const Duration(milliseconds: 500));
          }
        }
        photoId = photos.single['id'] as String;
        await tapQa(tester, 'shell.nav.mine');
        await tapQa(tester, 'mine.item.$withPhoto');
        await tapQa(tester, 'obs_detail.edit');
        await waitFor(tester, byQa('capture.screen'));
        await revealQa(tester, 'capture.photo.remove.0');
        await tapQa(tester, 'capture.photo.remove.0');
        await waitGone(tester, byQa('capture.photo.thumb.0'));
        await tapQa(tester, 'capture.save');
        await waitFor(tester, byQa('obs_detail.screen'));
        await expectPending(tester, 0, timeout: const Duration(seconds: 30));
        await goBack(tester);
        await openTrash(tester);
        await waitFor(tester, byQa('trash.item.$photoId'));
        await tapQa(tester, 'trash.item.$photoId.menu');
        await tapQa(tester, 'trash.item.$photoId.purge');
        await tapQa(tester, 'trash.purge.confirm');
        await waitGone(tester, byQa('trash.item.$photoId'));
        final (status, _) = await alice.raw(
          tester,
          'GET',
          '/api/v1/photos/$photoId',
        );
        expect(status, 404);
        final trash =
            await alice.get(tester, '/api/v1/me/trash') as Map<String, dynamic>;
        expect(
          (trash['items'] as List).where((i) => i['id'] == photoId),
          isEmpty,
        );
      },
    );

    await qaStep(tester, 'P31.07', 'Vider la corbeille', () async {
      await goBack(tester);
      final a = await newSyncedObservation(tester);
      final b = await newSyncedObservation(tester);
      await deleteFromDetail(tester, a);
      await deleteFromDetail(tester, b);
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      await waitToastGone(tester);
      final (seen, _) = await bruno.raw(
        tester,
        'GET',
        '/api/v1/observations/$a',
      );
      expect(
        seen,
        404,
        reason:
            'suppression non reçue par le serveur : ${await syncDiagnostics(tester)}',
      );
      await openTrash(tester);
      await waitFor(tester, byQa('trash.item.$a'));
      await tapQa(tester, 'trash.empty');
      await tapQa(tester, 'trash.empty.confirm');
      await waitFor(tester, byQa('trash.empty_state'));
      final trash =
          await alice.get(tester, '/api/v1/me/trash') as Map<String, dynamic>;
      expect(trash['items'], isEmpty);
    });
    qaFinish();
  });

  testWidgets('P31 Suppression de compte programmée', (tester) async {
    final name = 'qa_jetable_${uniqueRun()}';
    await createAccount(tester, name);
    await launchApp(tester);
    await loginAs(tester, name);

    Future<void> requestDeletion({required bool immediate}) async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.delete_account');
      await waitFor(tester, byQa('delete.screen'));
      await tapQa(tester, 'delete.mode.anonymise');
      await setSwitch(tester, 'delete.immediate', immediate);
      await enterQa(tester, 'delete.password', qaPassword);
      await tapQa(tester, 'delete.confirm');
      await tapQa(tester, 'delete.confirm_dialog.confirm');
      await waitFor(tester, byQa('auth.login.screen'));
    }

    await qaStep(tester, 'P31.08', 'Suppression programmée', () async {
      await requestDeletion(immediate: false);
      await expectTextIn(
        tester,
        'auth.account_deletion_scheduled',
        contains('Suppression programmée'),
      );
      await expectTextIn(
        tester,
        'auth.account_deletion_scheduled',
        contains('28 jours'),
      );
    });

    await qaStep(
      tester,
      'P31.09',
      'Reconnexion : annuler la suppression',
      () async {
        await loginFromLoginScreen(tester, name);
        await waitFor(tester, byQa('deletion.screen'));
        final due = DateTime.now().add(const Duration(days: 28));
        await expectTextIn(
          tester,
          'deletion.due_date',
          allOf(contains('${due.day}'), contains('${due.year}')),
        );
        await tapQa(tester, 'deletion.cancel');
        await waitFor(tester, byQa('shell.nav.map'));
      },
    );

    await qaStep(tester, 'P31.10', 'Effacer immédiatement', () async {
      await requestDeletion(immediate: false);
      await loginFromLoginScreen(tester, name);
      await waitFor(tester, byQa('deletion.screen'));
      await tapQa(tester, 'deletion.erase_now');
      await tester.tap(find.widgetWithText(SbButton, 'Effacer').last);
      await tester.pump(const Duration(milliseconds: 400));
      await enterQa(tester, 'deletion.password', qaPassword);
      await tapQa(tester, 'deletion.erase_now.confirm');
      await waitFor(tester, byQa('auth.login.screen'));
      await expectTextIn(
        tester,
        'auth.account_deleted',
        contains('Compte supprimé'),
      );
    });

    await qaStep(
      tester,
      'P31.11',
      'Compte effacé : reconnexion refusée',
      () async {
        await loginFromLoginScreen(tester, name);
        await expectTextIn(
          tester,
          'auth.error',
          contains('Pseudonyme ou mot de passe incorrect'),
        );
        final (status, body) = await QaApi().raw(
          tester,
          'POST',
          '/api/v1/auth/login',
          authenticated: false,
          json: {'login': name, 'password': qaPassword},
        );
        expect(status, 401);
        expect((body as Map)['code'], 'invalid_credentials');
      },
    );
    qaFinish();
  });
}
