import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P26 Médias : visibilité, modération, comptes', (tester) async {
    final ids = loadIds();
    final dataset = jsonDecode(File('${Directory.current.path}/../qa/seed/dataset.json').readAsStringSync())
        as Map<String, dynamic>;
    final nests = (dataset['nests'] as List).cast<Map<String, dynamic>>();
    final brunoNest = nests.firstWhere((n) => n['id'] == ids['NEST_BRUNO']);
    final brunoNestPoint = LatLng((brunoNest['lat'] as num).toDouble(), (brunoNest['lon'] as num).toDouble());
    const publicPoint = LatLng(48.699, 5.905);
    final clip = clipBytes('harrier_clip.mp4');
    final bruno = QaApi();
    await bruno.login(tester, 'obs_bruno');

    Future<void> addPhoto({String? observationId, String? nestId}) async {
      final response = await bruno.multipart(
        tester,
        '/api/v1/photos',
        fields: {'id': uuid4(), 'observation_id': ?observationId, 'nest_id': ?nestId},
        files: {'file': fixtureBytes('exif_gps.jpg'), 'thumb': fixtureBytes('photo_thumb.jpg')},
      );
      expect(response.status, 201, reason: String.fromCharCodes(response.bytes));
    }

    Future<String> addVideo({String? observationId, String? nestId}) async {
      final id = uuid4();
      final response = await bruno.uploadVideo(tester, id: id, observationId: observationId, nestId: nestId, file: clip);
      expect(response.status, 200, reason: String.fromCharCodes(response.bytes));
      expect(response.map['status'], 'ready');
      return id;
    }

    await addPhoto(observationId: ids['OBS_BRUNO_SENSIBLE']);
    await addVideo(observationId: ids['OBS_BRUNO_SENSIBLE']);
    await addPhoto(nestId: ids['NEST_BRUNO']);
    await addVideo(nestId: ids['NEST_BRUNO']);
    final publicVideo = await addVideo(observationId: ids['OBS_BRUNO_PUBLIC']);

    await launchApp(tester);
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P26.01', 'Alice : vidéo de OBS_BRUNO_PUBLIC', () async {
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, publicPoint);
      await waitFor(tester, byQa('obs_detail.screen'));
      await revealMedia(tester, 'obs_detail.video.0');
      await revealMedia(tester, 'obs_detail.video.0.play');
    });

    await qaStep(tester, 'P26.02', 'Alice : OBS_BRUNO_SENSIBLE exacte, médias visibles', () async {
      await goBack(tester);
      final sensitive = await pointOnServer(tester, 'obs_alice', '/api/v1/observations/${ids['OBS_BRUNO_SENSIBLE']}');
      await openObservationFromMap(tester, ids['OBS_BRUNO_SENSIBLE']!, sensitive, zoom: 18);
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectTextIn(tester, 'obs_detail.precision', contains('exacte'));
      await revealMedia(tester, 'obs_detail.photo.0');
      await revealMedia(tester, 'obs_detail.video.0');
    });

    await qaStep(tester, 'P26.03', 'API : compte en attente refusé partout', () async {
      final pending = QaApi();
      await pending.login(tester, 'obs_attente');
      final obs = await bruno.get(tester, '/api/v1/observations/${ids['OBS_BRUNO_SENSIBLE']}') as Map<String, dynamic>;
      final photoId = (obs['photos'] as List).single['id'] as String;
      final videoId = (obs['videos'] as List).single['id'] as String;
      final upload = await pending.multipart(
        tester,
        '/api/v1/photos',
        fields: {'id': uuid4(), 'observation_id': ids['OBS_ALICE_1']!},
        files: {'file': fixtureBytes('exif_gps.jpg'), 'thumb': fixtureBytes('photo_thumb.jpg')},
      );
      final createVideo = await pending.createVideo(
        tester,
        id: uuid4(),
        observationId: ids['OBS_ALICE_1'],
        file: clip,
      );
      for (final r in [
        upload,
        createVideo,
        await pending.send(tester, 'GET', '/api/v1/photos/$photoId'),
        await pending.send(tester, 'GET', '/api/v1/videos/$videoId'),
        await pending.send(tester, 'GET', '/api/v1/videos/$videoId/poster'),
      ]) {
        expect(r.status, 403);
        expect(r.code, 'account_pending');
      }
    });

    await qaStep(tester, 'P26.04', 'coord_chloe : NEST_BRUNO, photo et vidéo, sans suppression', () async {
      await goBack(tester);
      await logoutViaSettings(tester);
      await loginAs(tester, 'coord_chloe');
      await selectMarkerOnMap(tester, ids['NEST_BRUNO']!, brunoNestPoint, zoom: 16);
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('nest_detail.screen'));
      await revealQa(tester, 'nest_detail.photo.0');
      await waitFor(tester, byQa('nest_detail.video.0'));
      await expectAbsent(tester, 'nest_detail.video.0.delete');
    });

    await qaStep(tester, 'P26.05', 'admin_dan supprime la vidéo de OBS_BRUNO_PUBLIC', () async {
      await goBack(tester);
      await logoutViaSettings(tester);
      await loginAs(tester, 'admin_dan');
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, publicPoint);
      await revealMedia(tester, 'obs_detail.video.0');
      await tapQa(tester, 'obs_detail.video.0.delete');
      await tapQa(tester, 'obs_detail.video.0.delete.confirm');
      await waitGone(tester, byQa('obs_detail.video.0'));
      final alice = QaApi();
      await alice.login(tester, 'obs_alice');
      final obs = await alice.get(tester, '/api/v1/observations/${ids['OBS_BRUNO_PUBLIC']}') as Map<String, dynamic>;
      expect(obs['videos'], isEmpty);
      final admin = await adminApi(tester);
      final trash = await admin.get(tester, '/api/v1/admin/trash?type=video') as Map<String, dynamic>;
      expect((trash['items'] as List).where((i) => i['id'] == publicVideo), hasLength(1));
    });

    await qaStep(tester, 'P26.06', 'Exports : aucune URL de média', () async {
      final exporter = QaApi();
      await exporter.login(tester, 'admin_sans2fa');
      for (final path in [
        '/api/v1/exports/observations.csv',
        '/api/v1/exports/observations.geojson',
        '/api/v1/exports/nests.csv',
      ]) {
        final response = await exporter.send(tester, 'GET', path);
        expect(response.status, 200, reason: path);
        final text = utf8.decode(response.bytes).toLowerCase();
        expect(text, isNot(contains('video')), reason: path);
        expect(text, isNot(contains('/photos/')), reason: path);
        expect(text, isNot(contains('url_')), reason: path);
      }
    });

    await qaStep(tester, 'P26.07', 'Export personnel de Bruno', () async {
      final export = await bruno.get(tester, '/api/v1/me/export') as Map<String, dynamic>;
      final observations = (export['observations'] as List).cast<Map<String, dynamic>>();
      final sensitive = observations.firstWhere((o) => o['id'] == ids['OBS_BRUNO_SENSIBLE']);
      final video = (sensitive['videos'] as List).single as Map<String, dynamic>;
      expect(video['url_poster'], isNotEmpty);
      expect(video['duration_ms'], isNotNull);
    });

    await qaStep(tester, 'P26.08', 'Compte jetable anonymisé : médias conservés', () async {
      final name = 'qa_jetable_${uniqueRun()}';
      final temp = await createAccount(tester, name);
      final observationId = await createObservationApi(tester, temp);
      final photo = await temp.multipart(
        tester,
        '/api/v1/photos',
        fields: {'id': uuid4(), 'observation_id': observationId},
        files: {'file': fixtureBytes('exif_gps.jpg'), 'thumb': fixtureBytes('photo_thumb.jpg')},
      );
      expect(photo.status, 201);
      final video = await temp.uploadVideo(tester, observationId: observationId, file: clip);
      expect(video.status, 200);
      final (status, _) = await temp.raw(tester, 'DELETE', '/api/v1/me', json: {
        'password': qaPassword,
        'observations': 'anonymise',
        'immediate': true,
      });
      expect(status, anyOf(200, 204));
      final alice = QaApi();
      await alice.login(tester, 'obs_alice');
      final obs = await alice.get(tester, '/api/v1/observations/$observationId') as Map<String, dynamic>;
      expect(obs['author_id'], isNull);
      expect(obs['photos'], hasLength(1));
      expect((obs['photos'] as List).single['author_id'], isNull);
      expect(obs['videos'], hasLength(1));
      expect((obs['videos'] as List).single['author_id'], isNull);
    });
    qaFinish();
  });
}
