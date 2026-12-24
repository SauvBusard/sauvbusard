import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/device/photo_source.dart';
import 'package:sauvbusard/core/device/providers.dart';

import 'support/harness.dart';
import 'support/media_checks.dart';
import 'support/odd_images.dart';
import 'support/qa_step.dart';

Future<void> addGalleryPhoto(WidgetTester tester, int index) async {
  await tapQa(tester, 'capture.photo.add');
  await tapQa(tester, 'capture.photo.source.gallery');
  await waitFor(tester, byQa('photo_editor.screen'));
  await waitGone(tester, find.text('Traitement de la photo…'));
  await tapQa(tester, 'photo_editor.done_bar');
  await waitFor(tester, byQa('capture.photo.thumb.$index'));
}

void main() {
  initBinding();

  testWidgets('P27 Photos encodées sur l\'appareil', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final api = QaApi();
    await api.login(tester, 'obs_alice');
    final ids = loadIds();
    String? observationId;
    Map<String, dynamic>? photo;

    await qaStep(tester, 'P27.01', 'Photo de l\'appareil validée puis enregistrée', () async {
      final before = await localObservationIds(tester);
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await tapQa(tester, 'capture.photo.add');
      await tapQa(tester, 'capture.photo.source.camera');
      await waitFor(tester, byQa('photo_editor.screen'));
      await waitGone(tester, find.text('Traitement de la photo…'));
      await tapQa(tester, 'photo_editor.done_bar');
      await waitFor(tester, byQa('capture.photo.thumb.0'));
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      observationId = await newObservationId(tester, before);
      await expectPending(tester, 0, timeout: const Duration(seconds: 30));
      await tapQa(tester, 'shell.nav.mine');
      await revealQa(tester, 'mine.item.$observationId');
    });

    await qaStep(tester, 'P27.02', 'Fichiers stockés : JFIF seul, taille, progressif', () async {
      final obs = await api.get(tester, '/api/v1/observations/$observationId') as Map<String, dynamic>;
      final photos = obs['photos'] as List;
      expect(photos, hasLength(1));
      photo = photos.single as Map<String, dynamic>;
      final full = parseJpeg(await api.getBytes(tester, photo!['url_full'] as String));
      final thumb = parseJpeg(await api.getBytes(tester, photo!['url_thumb'] as String));
      for (final info in [full, thumb]) {
        expect(info.count(0xE0), 1, reason: 'un seul APP0');
        expect(info.count(0xE1), 0);
        expect(info.count(0xE2), 0);
        expect(info.count(0xFE), 0);
        expect(info.trailing, 0);
        expect(info.progressive, isTrue, reason: 'jpegli progressif');
        expect(info.components, anyOf(1, 3));
      }
      expect(full.longSide, lessThanOrEqualTo(2048));
      expect(photo!['bytes'] as int, lessThanOrEqualTo(1572864));
      expect(thumb.longSide, lessThanOrEqualTo(400));
      expect((full.width / full.height - thumb.width / thumb.height).abs() * full.height, lessThan(1.5));
    });

    final alice = ids['OBS_ALICE_2']!;
    Future<QaResponse> upload(
      String fileName,
      String thumbName, {
      String? parent,
      String? id,
    }) => api.multipart(
      tester,
      '/api/v1/photos',
      fields: {'id': id ?? uuid4(), 'observation_id': parent ?? alice},
      files: {'file': fixtureBytes(fileName), 'thumb': fixtureBytes(thumbName)},
    );

    await qaStep(tester, 'P27.03', 'API : EXIF GPS retiré, données entropiques identiques', () async {
      final sent = fixtureBytes('exif_gps.jpg');
      expect(parseJpeg(sent).count(0xE1), greaterThan(0));
      final id = uuid4();
      final created = await upload('exif_gps.jpg', 'photo_thumb.jpg', id: id);
      expect(created.status, 201, reason: utf8Text(created));
      final stored = await api.getBytes(tester, created.map['url_full'] as String);
      final info = parseJpeg(stored);
      expect(info.count(0xE1), 0);
      expect(info.count(0xE0), 1);
      expect(info.trailing, 0);
      expect(jpegEntropyData(stored), jpegEntropyData(sent));
      final again = await upload('exif_gps.jpg', 'photo_thumb.jpg', id: id);
      expect(again.status, 200);
    });

    await qaStep(tester, 'P27.04', 'API : formats et dimensions refusés', () async {
      final cases = <(String, String, String)>[
        ('photo.png', 'photo_thumb.jpg', 'media_unsupported_format'),
        ('arithmetic.jpg', 'photo_thumb.jpg', 'media_unsupported_format'),
        ('cmyk.jpg', 'photo_thumb.jpg', 'media_unsupported_format'),
        ('wide_4000.jpg', 'photo_thumb.jpg', 'media_dimensions_exceeded'),
        ('poster.jpg', 'square_thumb.jpg', 'media_thumbnail_mismatch'),
        ('orientation_6.jpg', 'photo_thumb.jpg', 'media_orientation_not_applied'),
      ];
      for (final (file, thumb, code) in cases) {
        final response = await upload(file, thumb);
        expect(response.status, 422, reason: '$file : ${utf8Text(response)}');
        expect(response.code, code, reason: file);
      }
    });

    await qaStep(tester, 'P27.05', 'Six photos au plus', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      for (var i = 0; i < 6; i++) {
        await addGalleryPhoto(tester, i);
      }
      await waitFor(tester, byQa('capture.photo.limit'));
      await expectTextIn(tester, 'capture.photo.limit', contains('6 photos maximum'));
      await expectAbsent(tester, 'capture.photo.add');
      final before = await localObservationIds(tester);
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      await newObservationId(tester, before);
      final filler = <QaResponse>[];
      for (var i = 0; i < 6; i++) {
        filler.add(await upload('exif_gps.jpg', 'photo_thumb.jpg', parent: ids['OBS_ALICE_3']));
      }
      expect(filler.map((r) => r.status), everyElement(anyOf(200, 201)));
      QaResponse? seventh;
      try {
        seventh = await upload('exif_gps.jpg', 'photo_thumb.jpg', parent: ids['OBS_ALICE_3']);
      } on SocketException {
        seventh = null;
      }
      if (seventh != null) {
        expect(seventh.status, 409);
        expect(seventh.code, 'media_limit_reached');
      }
      final obs = await api.get(tester, '/api/v1/observations/${ids['OBS_ALICE_3']}') as Map<String, dynamic>;
      expect(obs['photos'], hasLength(6));
    });
    await qaStep(tester, 'P27.06', 'Photos atypiques de la galerie : acceptées ou refusées avec l\'autre route', () async {
      await tapQa(tester, 'shell.nav.mine');
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      var next = 0;
      for (final photo in [transparentScreenshot(), exifRotatedJpeg()]) {
        photoSource(tester).nextPhoto = photo;
        await addGalleryPhoto(tester, next++);
        await expectAbsent(tester, 'capture.photo.error');
      }
      for (final bad in [pdfDocument(), emptyFile()]) {
        photoSource(tester).nextPhoto = bad;
        await tapQa(tester, 'capture.photo.add');
        await tapQa(tester, 'capture.photo.source.gallery');
        await waitFor(tester, byQa('capture.photo.error'));
        await expectTextIn(tester, 'capture.photo.error', contains('Appareil photo'));
        await expectAbsent(tester, 'capture.photo.thumb.$next');
      }
      photoSource(tester).failNext = const ImageIntakeException(ImageIntakeReason.cameraDenied, detail: 'picker:camera_access_denied');
      await tapQa(tester, 'capture.photo.add');
      await tapQa(tester, 'capture.photo.source.camera');
      await waitFor(tester, byQa('capture.photo.error'));
      await expectTextIn(tester, 'capture.photo.error', contains('Galerie'));
      await addGalleryPhoto(tester, next);
      await expectAbsent(tester, 'capture.photo.error');
    });

    await qaStep(tester, 'P27.07', 'Échec inattendu : message de l\'étape et ligne de code', () async {
      photoSource(tester).failNextWith = StateError('défaut simulé');
      await tapQa(tester, 'capture.photo.add');
      await tapQa(tester, 'capture.photo.source.gallery');
      await waitFor(tester, byQa('capture.photo.error'));
      await expectTextIn(tester, 'capture.photo.error', contains('La sélection de la photo a échoué'));
      await expectTextIn(tester, 'capture.photo.error', contains('Code : pick-StateError'));
      await expectTextIn(tester, 'capture.photo.error', isNot(contains('Cette photo n\'a pas pu être lue')));
    });

    await qaStep(tester, 'P27.08', 'Le journal de diagnostic garde l\'étape et le type, sans nom de fichier', () async {
      final entries = await tester.runAsync(() => readProvider(tester, diagnosticJournalProvider).entries());
      final journal = entries!.join('\n');
      expect(journal, contains('pick-StateError'));
      expect(journal, isNot(contains('/')));
    });
    qaFinish();
  });
}

String utf8Text(QaResponse r) => String.fromCharCodes(Uint8List.fromList(r.bytes));
