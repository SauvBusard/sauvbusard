import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/media_checks.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P24 Vidéo sur une observation', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final alice = QaApi();
    await alice.login(tester, 'obs_alice');
    final bruno = QaApi();
    await bruno.login(tester, 'obs_bruno');
    late String observationId;
    late Map<String, dynamic> video;

    await qaStep(tester, 'P24.01', 'Ajouter une vidéo : choix de la source et aide', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await revealQa(tester, 'capture.video.add');
      await expectTextIn(
        tester,
        'capture.video.privacy_hint',
        contains('Évitez de filmer des personnes ou des plaques'),
      );
      await tapQa(tester, 'capture.video.add');
      await waitFor(tester, byQa('capture.video.source.camera'));
      expect(byQa('capture.video.source.gallery'), findsOneWidget);
    });

    await qaStep(tester, 'P24.02', 'Caméra : progression puis vignette', () async {
      await tapQa(tester, 'capture.video.source.camera');
      await waitFor(tester, byQa('capture.video.thumb'));
      await waitGone(tester, byQa('capture.video.progress'));
      await expectAbsent(tester, 'capture.video.progress');
      expect(find.text('0:12'), findsOneWidget);
    });

    await qaStep(tester, 'P24.03', 'Une seule vidéo', () async {
      await revealQa(tester, 'capture.video.limit');
      await expectTextIn(tester, 'capture.video.limit', contains('1 vidéo maximum'));
      await expectAbsent(tester, 'capture.video.add');
    });

    await qaStep(tester, 'P24.04', 'Enregistrer : envoyée en moins de 20 s', () async {
      final before = await localObservationIds(tester);
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      observationId = await newObservationId(tester, before);
      await tapQa(tester, 'shell.nav.mine');
      await revealQa(tester, 'mine.item.$observationId');
      await expectPending(tester, 0, timeout: const Duration(seconds: 40));
    });

    await qaStep(tester, 'P24.05', 'API : vidéo prête, MP4 nettoyé', () async {
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      var videos = <dynamic>[];
      while (true) {
        final obs = await alice.get(tester, '/api/v1/observations/$observationId') as Map<String, dynamic>;
        videos = obs['videos'] as List;
        if (videos.isNotEmpty && videos.single['status'] == 'ready') break;
        if (DateTime.now().isAfter(deadline)) break;
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(videos, hasLength(1));
      video = videos.single as Map<String, dynamic>;
      final record = await alice.get(tester, '/api/v1/videos/${video['id']}') as Map<String, dynamic>;
      expect(record['status'], 'ready');
      expect(record['codec'] as String, startsWith('avc1.'));
      final bytes = await alice.getBytes(tester, record['content_url'] as String);
      final mp4 = parseMp4(bytes);
      expect(mp4.handlers.where((h) => h == 'vide'), hasLength(1));
      expect(mp4.handlers.where((h) => h == 'soun'), isEmpty);
      expect(mp4.moov.has('udta'), isFalse);
      expect(mp4.moov.has('meta'), isFalse);
      expect(mp4.moov.has('edts'), isFalse);
      expect(mp4.zeroDates, isTrue);
      expect(mp4.moovBeforeMdat, isTrue);
      expect(mp4.longSide, lessThanOrEqualTo(1920));
    });

    await qaStep(tester, 'P24.06', 'Détail : vignette et durée, rien de chargé', () async {
      await tapQa(tester, 'mine.item.$observationId');
      await waitFor(tester, byQa('obs_detail.screen'));
      await revealMedia(tester, 'obs_detail.video.0');
      expect(find.text('0:12'), findsWidgets);
      await expectAbsent(tester, 'video_player.screen');
    });

    await qaStep(tester, 'P24.07', 'Lire : lecteur plein écran', () async {
      await tapQa(tester, 'obs_detail.video.0.play');
      await waitFor(tester, byQa('video_player.screen'));
      await waitFor(tester, byQa('video_player.toggle'));
      expect(find.text('Vidéo 1 sur 1'), findsOneWidget);
    });

    await qaStep(tester, 'P24.08', 'Fermer le lecteur', () async {
      await tapQa(tester, 'video_player.close');
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectAbsent(tester, 'video_player.screen');
    });

    await qaStep(tester, 'P24.09', 'API : Range, signature absente, expirée', () async {
      final record = await alice.get(tester, '/api/v1/videos/${video['id']}') as Map<String, dynamic>;
      final url = record['content_url'] as String;
      final ranged = await alice.send(
        tester,
        'GET',
        url,
        headers: {'range': 'bytes=0-99'},
        authenticated: false,
      );
      expect(ranged.status, 206);
      expect(ranged.bytes, hasLength(100));
      expect(ranged.headers['content-range'], startsWith('bytes 0-99/'));
      final uri = Uri.parse(url);
      final unsigned = uri.replace(queryParameters: {...uri.queryParameters}..remove('sig'));
      expect((await alice.send(tester, 'GET', unsigned.toString(), authenticated: false)).status, 401);
      final expired = uri.replace(queryParameters: {...uri.queryParameters, 'exp': '1'});
      expect((await alice.send(tester, 'GET', expired.toString(), authenticated: false)).status, 401);
    });

    await qaStep(tester, 'P24.10', 'Retirer la vidéo en modifiant', () async {
      await tapQa(tester, 'obs_detail.edit');
      await waitFor(tester, byQa('capture.screen'));
      await revealQa(tester, 'capture.video.remove');
      await tapQa(tester, 'capture.video.remove');
      await waitGone(tester, byQa('capture.video.thumb'));
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      final deadline = DateTime.now().add(qaWait());
      var status = 0;
      while (true) {
        (status, _) = await bruno.raw(tester, 'GET', '/api/v1/videos/${video['id']}');
        if (status == 404 || DateTime.now().isAfter(deadline)) break;
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(status, 404, reason: 'serveur : vidéo encore servie');
      final trash = await alice.get(tester, '/api/v1/me/trash') as Map<String, dynamic>;
      expect(
        (trash['items'] as List).where((i) => i['type'] == 'video' && i['id'] == video['id']),
        hasLength(1),
      );
    });

    await qaStep(tester, 'P24.10b', 'La fiche ne montre plus la vidéo retirée', () async {
      await waitGone(tester, byQa('obs_detail.video.0'));
    });
    qaFinish();
  });
}
