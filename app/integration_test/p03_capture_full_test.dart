import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

({int width, int height}) previewDims(WidgetTester tester) {
  final raw = tester.widget<RawImage>(
    find.descendant(of: byQa('photo_editor.preview'), matching: find.byType(RawImage)).first,
  );
  return (width: raw.image!.width, height: raw.image!.height);
}

Future<double> previewLuma(WidgetTester tester) async {
  final raw = tester.widget<RawImage>(
    find.descendant(of: byQa('photo_editor.preview'), matching: find.byType(RawImage)).first,
  );
  final ui.Image image = raw.image!;
  final data = await tester.runAsync(() => image.toByteData(format: ui.ImageByteFormat.rawRgba));
  return _luma(data!.buffer.asUint8List(), 4);
}

double _luma(Uint8List rgba, int stride) {
  var total = 0.0;
  var n = 0;
  for (var i = 0; i + 2 < rgba.length; i += stride) {
    total += 0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2];
    n++;
  }
  return total / n;
}

Uint8List thumbBytes(WidgetTester tester, String key) {
  final image = tester.widget<Image>(
    find.descendant(of: byQa(key), matching: find.byType(Image)).first,
  );
  var provider = image.image;
  if (provider is ResizeImage) provider = provider.imageProvider;
  return (provider as MemoryImage).bytes;
}

Future<void> waitEditorIdle(WidgetTester tester) async {
  await waitGone(tester, find.text('Traitement de la photo…'));
  await waitFor(tester, find.descendant(of: byQa('photo_editor.preview'), matching: find.byType(RawImage)));
}

void main() {
  initBinding();

  testWidgets('P03 Saisie complète avec photo retouchée', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    late String observationId;
    late double lumaBefore;

    await qaStep(tester, 'P03.01', 'Ouvrir « + Observation »', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.location.summary', allOf(matches(RegExp(r'±\s*8')), contains('GPS')));
      await expectTextIn(tester, 'capture.datetime', contains('10:00'));
    });

    await qaStep(tester, 'P03.01b', 'Fermer avec ✕ après une saisie : le brouillon est repris, Abandonner le vide', () async {
      await enterQa(tester, 'capture.notes', 'Brouillon');
      await tapQa(tester, 'capture.close');
      await waitGone(tester, byQa('capture.screen'));
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.draft.notice', contains('Observation en cours reprise'));
      expect(fieldValue(tester, 'capture.notes'), 'Brouillon');
      await tapQa(tester, 'capture.draft.discard');
      await waitFor(tester, byQa('capture.draft.discard_confirm'));
      await tapQa(tester, 'capture.draft.keep');
      await waitGone(tester, byQa('capture.draft.discard_confirm'));
      expect(fieldValue(tester, 'capture.notes'), 'Brouillon');
      await tapQa(tester, 'capture.draft.discard');
      await tapQa(tester, 'capture.draft.discard_confirm');
      await waitGone(tester, byQa('capture.draft.notice'));
      await waitFor(tester, byQa('capture.notes'));
      expect(fieldValue(tester, 'capture.notes'), '');
    });

    await qaStep(tester, 'P03.01c', 'Date future : la pastille est en erreur et le message ouvre le sélecteur', () async {
      await pickDate(tester, 'capture.datetime', '20/06/2026');
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 400));
      await waitFor(tester, byQa('capture.validation_error'));
      await expectTextIn(tester, 'capture.validation_error', contains('futur'));
      await tapQa(tester, 'capture.validation_error');
      await waitFor(tester, find.byType(DatePickerDialog));
      await tester.tap(find.text('Annuler'));
      await waitGone(tester, find.byType(DatePickerDialog));
      await pickDate(tester, 'capture.datetime', '15/06/2026');
      await tester.tap(find.text('OK'));
      await tester.pump(const Duration(milliseconds: 400));
      await waitGone(tester, byQa('capture.validation_error'));
      await expectTextIn(tester, 'capture.datetime', contains('10:00'));
    });

    await qaStep(tester, 'P03.02', 'Espèce : Busard cendré', () async {
      await chooseOption(tester, 'capture.species', 'pygargus');
      await expectTextIn(tester, 'capture.species', contains('Busard cendré'));
    });

    await qaStep(tester, 'P03.03', 'Sexe : Mâle', () async {
      await chooseOption(tester, 'capture.sex', 'male');
      await expectTextIn(tester, 'capture.sex', contains('Mâle'));
    });

    await qaStep(tester, 'P03.04', 'Comportement : 5 – Passage de proie', () async {
      await tapQa(tester, 'capture.behaviour');
      await waitFor(tester, byQa('capture.behaviour.sheet'));
      await revealQa(tester, 'capture.behaviour.option.5');
      await expectTextIn(
        tester,
        'capture.behaviour.option.5',
        allOf(contains('Passage de proie'), isNot(contains('Le mâle apporte une proie'))),
      );
      expect(byQa('capture.behaviour.option.8'), findsNothing);
      await tapQa(tester, 'capture.behaviour.option.5');
      await waitGone(tester, byQa('capture.behaviour.sheet'));
      await expectTextIn(tester, 'capture.behaviour', contains('Passage de proie · indice 5'));
      await waitFor(tester, byQa('capture.nest_likely_hint'));
      await expectTextIn(
        tester,
        'capture.nest_likely_hint',
        contains('Nidification certaine : un nid est sans doute proche.'),
      );
    });

    await qaStep(tester, 'P03.04b', 'Le lien « Créer une fiche de nid » cède la place au message', () async {
      await expectAbsent(tester, 'capture.create_nest');
    });

    await qaStep(tester, 'P03.04c', 'Fiche nid depuis le message de nidification probable', () async {
      await revealQa(tester, 'capture.nest_likely_action');
      await expectTextIn(tester, 'capture.nest_likely_action', contains('Créer une fiche de nid'));
      await tapQa(tester, 'capture.nest_likely_action');
      await waitFor(tester, byQa('nest_form.screen'));
      await goBack(tester);
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.behaviour', contains('Passage de proie · indice 5'));
    });

    await qaStep(tester, 'P03.05', 'Marquage : Lu', () async {
      await chooseOption(tester, 'capture.tag_status', 'read');
      await waitFor(tester, byQa('capture.wing_tag_code'));
      await waitFor(tester, byQa('capture.ring_number'));
    });

    await qaStep(tester, 'P03.06', 'Saisir marque r12 et bague FRP-0001', () async {
      await enterQa(tester, 'capture.wing_tag_code', 'r12');
      await enterQa(tester, 'capture.ring_number', 'FRP-0001');
      expect(fieldValue(tester, 'capture.wing_tag_code'), 'R12');
      expect(fieldValue(tester, 'capture.ring_number'), 'FRP-0001');
    });

    await qaStep(tester, 'P03.07', 'Mélanique et effectif 3', () async {
      await setSwitch(tester, 'capture.melanistic', true);
      expect(switchValue(tester, 'capture.melanistic'), isTrue);
      await tapQa(tester, 'capture.count.inc');
      await tapQa(tester, 'capture.count.inc');
      expect(fieldValue(tester, 'capture.count'), '3');
    });

    await qaStep(tester, 'P03.08', 'Notes', () async {
      await enterQa(tester, 'capture.notes', 'Chasse au-dessus du colza');
      expect(fieldValue(tester, 'capture.notes'), 'Chasse au-dessus du colza');
    });

    await qaStep(tester, 'P03.09', 'Ajouter une photo avec l\'appareil photo', () async {
      await tapQa(tester, 'capture.photo.add');
      await tapQa(tester, 'capture.photo.source.camera');
      await waitFor(tester, byQa('photo_editor.screen'));
      await waitEditorIdle(tester);
    });

    await qaStep(tester, 'P03.10', 'Rotation, recadrage, luminosité +20 %', () async {
      final original = previewDims(tester);
      await tapQa(tester, 'photo_editor.rotate');
      await tapQa(tester, 'photo_editor.crop');
      await waitEditorIdle(tester);
      final rotated = previewDims(tester);
      expect(rotated.width, original.height);
      expect(rotated.height, original.width);

      await tapQa(tester, 'photo_editor.crop');
      await waitEditorIdle(tester);
      final cropped = previewDims(tester);
      expect(cropped.width * cropped.height, lessThan(rotated.width * rotated.height));
      lumaBefore = await previewLuma(tester);

      await tapQa(tester, 'photo_editor.brightness_tool');
      await waitFor(tester, byQa('photo_editor.brightness_slider'));
      final slider = byQa('photo_editor.brightness');
      final width = tester.getSize(slider).width;
      await tester.drag(slider, Offset(0.2 * (width - 48), 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('20 %'), findsWidgets);
    });

    await qaStep(tester, 'P03.11', 'Valider la photo', () async {
      await tapQa(tester, 'photo_editor.done_bar');
      await waitFor(tester, byQa('capture.photo.thumb.0'));
      expect(byQa('capture.photo.blur.0'), findsNothing);
      final decoded = img.decodeJpg(thumbBytes(tester, 'capture.photo.thumb.0'))!;
      var total = 0.0;
      var n = 0;
      for (final p in decoded) {
        total += 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
        n++;
      }
      expect(total / n, greaterThan(lumaBefore));
    });

    await qaStep(tester, 'P03.12', 'Enregistrer', () async {
      final idsBefore = await localObservationIds(tester);
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      await expectTextIn(tester, 'capture.saved', contains('Observation enregistrée'));
      observationId = await newObservationId(tester, idsBefore);
      await focusMap(tester, const LatLng(48.68, 5.89), 16);
      await waitFor(tester, byQa('map.marker.$observationId'));
    });

    await qaStep(tester, 'P03.13', 'Saisies : ligne envoyée', () async {
      await tapQa(tester, 'shell.nav.mine');
      await revealQa(tester, 'mine.item.$observationId');
      await expectTextIn(tester, 'mine.item.$observationId', allOf(contains('cendré'), contains('3')));
      final sync = find.descendant(of: byQa('mine.item.$observationId.sync'), matching: find.byType(Tooltip));
      final deadline = DateTime.now().add(const Duration(seconds: 10) * (qaWait().inSeconds ~/ 10));
      while (tester.widget<Tooltip>(sync.first).message != 'Envoyée') {
        if (DateTime.now().isAfter(deadline)) fail('synchro non terminée en 10 s');
        await tester.pump(const Duration(milliseconds: 200));
      }
    });

    await qaStep(tester, 'P03.14', 'Ouvrir la saisie', () async {
      await tapQa(tester, 'mine.item.$observationId');
      await waitFor(tester, byQa('obs_detail.screen'));
      await waitFor(tester, byQa('obs_detail.photo.0'));
      await expectTextIn(tester, 'obs_detail.precision', contains('exacte'));
      await revealQa(tester, 'obs_detail.precision');
      expect(find.text('Passage de proie · indice 5', findRichText: true), findsOneWidget);
      expect(find.textContaining('R12'), findsWidgets);
    });

    await qaStep(tester, 'P03.15', 'Télécharger la photo via l\'API', () async {
      final api = QaApi();
      await api.login(tester, 'obs_alice');
      final obs = await api.get(tester, '/api/v1/observations/$observationId') as Map<String, dynamic>;
      final photos = obs['photos'] as List<dynamic>;
      expect(photos, hasLength(1));
      final bytes = await api.getBytes(tester, (photos.first as Map<String, dynamic>)['url_full'] as String);
      final info = jpegInfo(bytes);
      expect(info.exif, isFalse);
      expect(info.width > info.height ? info.width : info.height, lessThanOrEqualTo(2048));
      expect(info.width, greaterThan(0));
    });
    qaFinish();
  });
}
