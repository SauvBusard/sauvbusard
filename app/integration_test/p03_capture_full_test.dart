import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:image/image.dart' as img;

import 'support/harness.dart';
import 'support/qa_step.dart';

({int width, int height}) previewDims(WidgetTester tester) {
  final image = tester.widget<Image>(
    find.descendant(of: byQa('photo_editor.preview'), matching: find.byType(Image)).first,
  );
  final info = jpegInfo((image.image as MemoryImage).bytes);
  return (width: info.width, height: info.height);
}

Uint8List previewBytes(WidgetTester tester) {
  final image = tester.widget<Image>(
    find.descendant(of: byQa('photo_editor.preview'), matching: find.byType(Image)).first,
  );
  return (image.image as MemoryImage).bytes;
}

double meanLuma(Uint8List bytes) {
  final decoded = img.decodeJpg(bytes)!;
  var total = 0.0;
  var n = 0;
  for (final p in decoded) {
    total += 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
    n++;
  }
  return total / n;
}

Future<void> waitEditorIdle(WidgetTester tester) async {
  await waitGone(tester, find.text('Traitement de la photo…'));
  await waitFor(tester, byQa('photo_editor.preview'));
}

void main() {
  initBinding();

  testWidgets('P03 Saisie complète avec photo retouchée', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');
    late String observationId;
    late Uint8List beforeBrightness;


    await qaStep(tester, 'P03.01', 'Ouvrir « + Observation »', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.location.summary', contains('48.68000, 5.89000 ± 8 m'));
      await expectTextIn(tester, 'capture.datetime', contains('15/06/2026 10:00'));
    });

    await qaStep(tester, 'P03.02', 'Espèce : Busard cendré', () async {
      await chooseOption(tester, 'capture.species', 'capture.species.option.pygargus');
      await expectTextIn(tester, 'capture.species', contains('Busard cendré'));
    });

    await qaStep(tester, 'P03.03', 'Sexe : Mâle', () async {
      await chooseOption(tester, 'capture.sex', 'capture.sex.option.male');
      await expectTextIn(tester, 'capture.sex', contains('Mâle'));
    });

    await qaStep(tester, 'P03.04', 'Comportement : 5 – Passage de proie', () async {
      await chooseOption(tester, 'capture.behaviour', 'capture.behaviour.option.5');
      await expectTextIn(tester, 'capture.behaviour', contains('Passage de proie'));
      await waitFor(tester, byQa('capture.sensitive_hint'));
      await expectTextIn(tester, 'capture.sensitive_hint', contains('Observation sensible : position floutée pour les autres'),
      );
    });

    await qaStep(tester, 'P03.05', 'Marquage : Lu', () async {
      await chooseOption(tester, 'capture.tag_status', 'capture.tag_status.option.read');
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
      await tapQa(tester, 'capture.melanistic');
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
      await waitEditorIdle(tester);
      final rotated = previewDims(tester);
      expect(rotated.width, original.height);
      expect(rotated.height, original.width);

      await tapQa(tester, 'photo_editor.crop');
      await tester.pump(const Duration(milliseconds: 500));
      await tapQa(tester, 'photo_editor.crop');
      await waitEditorIdle(tester);
      final cropped = previewDims(tester);
      expect(cropped.width * cropped.height, lessThan(rotated.width * rotated.height));

      final slider = byQa('photo_editor.brightness');
      final width = tester.getSize(slider).width;
      await tester.drag(slider, Offset(0.2 * (width - 48), 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('20 %'), findsWidgets);
      beforeBrightness = previewBytes(tester);
    });

    await qaStep(tester, 'P03.11', 'Valider la photo', () async {
      await tapQa(tester, 'photo_editor.done');
      await waitFor(tester, byQa('capture.photo.thumb.0'));
      expect(byQa('capture.photo.blur.0'), findsNothing);
      final thumb = tester.widget<Image>(
        find.descendant(of: byQa('capture.photo.thumb.0'), matching: find.byType(Image)).first,
      );
      final finalBytes = (thumb.image as ResizeImage).imageProvider is MemoryImage
          ? ((thumb.image as ResizeImage).imageProvider as MemoryImage).bytes
          : (thumb.image as MemoryImage).bytes;
      expect(meanLuma(finalBytes), greaterThan(meanLuma(beforeBrightness)));
    });

    await qaStep(tester, 'P03.12', 'Enregistrer', () async {
      final idsBefore = await localObservationIds(tester);
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      observationId = await newObservationId(tester, idsBefore);
      await focusMap(tester, const LatLng(48.68, 5.89), 16);
      await waitFor(tester, byQa('map.marker.$observationId'));
    });

    await qaStep(tester, 'P03.13', 'Mes saisies : ligne envoyée', () async {
      await tapQa(tester, 'shell.nav.mine');
      await waitFor(tester, byQa('mine.item.$observationId'));
      await expectTextIn(tester, 'mine.item.$observationId', allOf(contains('Busard cendré'), contains('3')));
      final sync = find.descendant(
        of: byQa('mine.item.$observationId.sync'),
        matching: find.byType(Tooltip),
      );
      final deadline = DateTime.now().add(const Duration(seconds: 10));
      while (tester.widget<Tooltip>(sync.first).message != 'Envoyée') {
        if (DateTime.now().isAfter(deadline)) {
          fail('synchro non terminée en 10 s');
        }
        await tester.pump(const Duration(milliseconds: 200));
      }
    });

    await qaStep(tester, 'P03.14', 'Ouvrir la saisie', () async {
      await tapQa(tester, 'mine.item.$observationId');
      await waitFor(tester, byQa('obs_detail.screen'));
      await waitFor(tester, byQa('obs_detail.photo.0'));
      await expectTextIn(tester, 'obs_detail.precision', contains('exacte'));
      expect(find.textContaining('R12'), findsWidgets);
    });

    await qaStep(tester, 'P03.15', 'Télécharger la photo via l\'API', () async {
      final api = QaApi();
      await api.login(tester, 'alice@example.test');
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
