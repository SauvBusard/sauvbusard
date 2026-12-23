import 'package:busard_media/busard_media.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/capture/media/capture_media.dart';
import 'package:sauvbusard/features/capture/media/fake_video_platform.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P25 Vidéo : découpe, limites, reprise d\'envoi', (tester) async {
    final platform = FakeVideoPlatform();
    await launchApp(
      tester,
      overrides: [captureVideoPipelineProvider.overrideWithValue(VideoPipeline(platform: platform))],
    );
    await loginAs(tester, 'obs_alice');
    final api = QaApi();
    await api.login(tester, 'obs_alice');
    final ids = loadIds();
    final gate = installChunkGate(tester, cutOnRequest: 3);
    gate.cutting = false;
    late String observationId;

    Future<void> openVideoSource(String source) async {
      await revealQa(tester, 'capture.video.add');
      await tapQa(tester, 'capture.video.add');
      await tapQa(tester, 'capture.video.source.$source');
    }

    await qaStep(tester, 'P25.01', 'Galerie : vidéo de 45 s, écran de découpe', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await openVideoSource('gallery');
      await waitFor(tester, byQa('video_trim.screen'));
      await waitFor(tester, byQa('video_trim.window'));
      await expectTextIn(tester, 'video_trim.duration', allOf(contains('0:30'), contains('0:00')));
    });

    await qaStep(tester, 'P25.02', 'Glisser le début à 10 s puis valider', () async {
      final strip = tester.getSize(byQa('video_trim.strip')).width;
      await tester.drag(byQa('video_trim.window'), Offset(strip * 10 / 45, 0));
      await tester.pump(const Duration(milliseconds: 300));
      await expectTextIn(tester, 'video_trim.duration', matches(RegExp(r'0:30 de 0:(0[89]|10) à 0:(3[89]|40)')));
      await tapQa(tester, 'video_trim.confirm');
      await waitFor(tester, byQa('capture.video.thumb'));
      await waitGone(tester, find.textContaining('Vidéo en préparation'));
      expect(find.text('0:30'), findsOneWidget);
    });

    await qaStep(tester, 'P25.03', 'Retirer puis annuler la découpe', () async {
      await revealQa(tester, 'capture.video.remove');
      await tapQa(tester, 'capture.video.remove');
      await waitGone(tester, byQa('capture.video.thumb'));
      await openVideoSource('gallery');
      await waitFor(tester, byQa('video_trim.screen'));
      await tapQa(tester, 'video_trim.cancel');
      await waitFor(tester, byQa('capture.screen'));
      await expectAbsent(tester, 'capture.video.thumb');
    });

    await qaStep(tester, 'P25.04', 'Vidéo trop longue refusée', () async {
      platform.failNext = VideoErrorCode.tooLong;
      await openVideoSource('camera');
      await waitFor(tester, byQa('capture.video.error'));
      await expectTextIn(tester, 'capture.video.error', contains('30 secondes au maximum'));
      await expectAbsent(tester, 'capture.video.thumb');
    });

    await qaStep(tester, 'P25.05', 'Réseau coupé après le 2e morceau', () async {
      await openVideoSource('camera');
      await waitFor(tester, byQa('capture.video.thumb'));
      final before = await localObservationIds(tester);
      gate.cutting = false;
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      observationId = await newObservationId(tester, before);
      final deadline = DateTime.now().add(qaWait());
      while (!gate.cutting) {
        if (DateTime.now().isAfter(deadline)) fail('le 3e morceau n\'a pas été tenté');
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(gate.starts, [0, 1048576]);
      await expectSyncFailed(tester);
    });

    await qaStep(tester, 'P25.06', 'Réseau rétabli : reprise à l\'octet 2 097 152', () async {
      gate.cutting = false;
      await setOnline(tester, false);
      await setOnline(tester, true);
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      var status = '';
      while (status != 'ready') {
        if (DateTime.now().isAfter(deadline)) fail('vidéo non prête : $status, morceaux ${gate.starts}, local : ${await localVideoStates(tester)}');
        final obs = await api.get(tester, '/api/v1/observations/$observationId') as Map<String, dynamic>;
        final videos = obs['videos'] as List;
        status = videos.isEmpty ? '' : videos.single['status'] as String;
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(gate.starts.skip(2).first, 2097152);
      expect(gate.starts.where((s) => s == 0), hasLength(1));
    });

    await qaStep(tester, 'P25.07', 'API : fichiers vidéo invalides', () async {
      final cases = <(String, String)>[
        ('with_audio.mp4', 'video_extra_tracks'),
        ('hevc.mp4', 'video_codec_unsupported'),
        ('uhd_4k.mp4', 'media_dimensions_exceeded'),
        ('fps60.mp4', 'video_frame_rate_exceeded'),
        ('long_31s.mp4', 'video_too_long'),
        ('bitrate_6m.mp4', 'video_bitrate_exceeded'),
      ];
      for (final (name, code) in cases) {
        final id = uuid4();
        final response = await api.uploadVideo(
          tester,
          id: id,
          observationId: ids['OBS_ALICE_4'],
          file: fixtureBytes(name),
        );
        expect(response.status, 422, reason: name);
        expect(response.code, code, reason: name);
        expect((await api.raw(tester, 'GET', '/api/v1/videos/$id')).$1, 404, reason: '$name supprimé');
      }
    });

    await qaStep(tester, 'P25.08', 'API : limites et erreurs d\'envoi', () async {
      final clip = clipBytes('harrier_clip.mp4');
      final first = await api.uploadVideo(tester, observationId: ids['OBS_ALICE_5'], file: clip);
      expect(first.status, 200, reason: String.fromCharCodes(first.bytes));
      expect(first.map['status'], 'ready');
      final second = await api.createVideo(tester, id: uuid4(), observationId: ids['OBS_ALICE_5'], file: clip);
      expect(second.status, 409);
      expect(second.code, 'media_limit_reached');

      final id = uuid4();
      final created = await api.createVideo(tester, id: id, observationId: ids['OBS_ALICE_6'], file: clip);
      expect(created.status, 201);
      final wrongOffset = await api.putVideoChunk(tester, id, clip, 1048576);
      expect(wrongOffset.status, 409);
      expect(wrongOffset.code, 'upload_offset_mismatch');
      expect(wrongOffset.headers['upload-offset'], '0');

      final corrupt = uuid4();
      final bad = await api.uploadVideo(
        tester,
        id: corrupt,
        observationId: ids['OBS_ALICE_3'],
        file: clip,
        checksum: '0' * 64,
      );
      expect(bad.status, 422);
      expect(bad.code, 'upload_checksum_mismatch');

      final huge = await api.createVideo(
        tester,
        id: uuid4(),
        observationId: ids['OBS_ALICE_3'],
        file: clip,
        declaredBytes: 17 * 1048576,
      );
      expect(huge.status, 413);
      expect(huge.code, 'media_too_large');
    });

    await qaStep(tester, 'P25.09', 'Nid : deux vidéos au plus', () async {
      await tapQa(tester, 'shell.nav.nests');
      await tapQa(tester, 'nests.new');
      await waitFor(tester, byQa('nest_form.screen'));
      await tapQa(tester, 'nest_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      for (var i = 0; i < 2; i++) {
        await tapQa(tester, 'nest_detail.video.add');
        await tapQa(tester, 'nest_detail.video.source.camera');
        await revealQa(tester, 'nest_detail.video.$i');
      }
      await revealQa(tester, 'nest_detail.video.limit');
      await expectAbsent(tester, 'nest_detail.video.add');
    });

    await qaStep(tester, 'P25.09b', 'Nid : supprimer une vidéo puis annuler', () async {
      await expectVideosSent(tester);
      await expectPending(tester, 0, timeout: const Duration(seconds: 40));
      tick(tester);
      await tapQa(tester, 'nest_detail.video.1.delete');
      await tapQa(tester, 'nest_detail.video.confirm');
      await waitGone(tester, byQa('nest_detail.video.1'));
      tick(tester);
      await tapQa(tester, 'nest_detail.undo');
      await revealQa(tester, 'nest_detail.video.1');
      await expectPending(tester, 0, timeout: const Duration(seconds: 40));
      await revealQa(tester, 'nest_detail.video.1');
    });
    qaFinish();
  });
}
