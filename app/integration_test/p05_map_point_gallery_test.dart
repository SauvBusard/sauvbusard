import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

({double lat, double lon}) coords(WidgetTester tester) {
  final parts = textIn(tester, 'location_picker.coords').split(',').map((e) => double.parse(e.trim())).toList();
  return (lat: parts[0], lon: parts[1]);
}

void main() {
  initBinding();

  testWidgets('P05 Point déplacé sur la carte et photo de galerie', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    late ({double lat, double lon}) chosen;

    await qaStep(tester, 'P05.01', 'Ouvrir « Ajuster sur la carte »', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await tapQa(tester, 'capture.location.edit_on_map');
      await waitFor(tester, byQa('location_picker.map'));
      final c = coords(tester);
      expect(c.lat, closeTo(48.68, 0.0001));
      expect(c.lon, closeTo(5.89, 0.0001));
    });

    await qaStep(tester, 'P05.02', 'Glisser la carte de 200 px vers la gauche', () async {
      final start = coords(tester);
      await tester.drag(byQa('location_picker.map'), const Offset(-200, 0));
      await tester.pump(const Duration(milliseconds: 500));
      chosen = coords(tester);
      expect(chosen.lon, greaterThan(start.lon));
    });

    await qaStep(tester, 'P05.03', 'Valider ce point', () async {
      await tapQa(tester, 'location_picker.confirm');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.location.summary', contains('Point choisi sur la carte'));
      await expectTextIn(tester, 'capture.location.summary', isNot(contains('±')));
    });

    await qaStep(tester, 'P05.04', 'Rouvrir, recentrer sur ma position, annuler', () async {
      await tapQa(tester, 'capture.location.edit_on_map');
      await waitFor(tester, byQa('location_picker.map'));
      final reopened = coords(tester);
      expect(reopened.lat, closeTo(chosen.lat, 0.00002));
      expect(reopened.lon, closeTo(chosen.lon, 0.00002));
      await tapQa(tester, 'location_picker.recenter');
      await tester.pump(const Duration(milliseconds: 500));
      expect(coords(tester).lon, closeTo(5.89, 0.0001));
      await tapQa(tester, 'location_picker.cancel');
      await waitFor(tester, byQa('capture.screen'));
      await tapQa(tester, 'capture.location.edit_on_map');
      await waitFor(tester, byQa('location_picker.map'));
      final again = coords(tester);
      expect(again.lat, closeTo(chosen.lat, 0.00002));
      expect(again.lon, closeTo(chosen.lon, 0.00002));
      await tapQa(tester, 'location_picker.cancel');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.location.summary', contains('Point choisi sur la carte'));
    });

    await qaStep(tester, 'P05.05', 'Photo de la galerie sans retouche', () async {
      await tapQa(tester, 'capture.photo.add');
      await tapQa(tester, 'capture.photo.source.gallery');
      await waitFor(tester, byQa('photo_editor.screen'));
      await waitGone(tester, find.text('Traitement de la photo…'));
      await tapQa(tester, 'photo_editor.done_bar');
      await waitFor(tester, byQa('capture.photo.thumb.0'));
    });

    await qaStep(tester, 'P05.06', 'Ajouter une 2e photo puis la retirer', () async {
      await tapQa(tester, 'capture.photo.add');
      await tapQa(tester, 'capture.photo.source.gallery');
      await waitFor(tester, byQa('photo_editor.screen'));
      await waitGone(tester, find.text('Traitement de la photo…'));
      await tapQa(tester, 'photo_editor.done_bar');
      await waitFor(tester, byQa('capture.photo.thumb.1'));
      await tapQa(tester, 'capture.photo.remove.1');
      await waitGone(tester, byQa('capture.photo.thumb.1'));
      expect(byQa('capture.photo.thumb.0'), findsOneWidget);
    });

    await qaStep(tester, 'P05.07', 'Enregistrer et ouvrir le détail', () async {
      final before = await localObservationIds(tester);
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      final id = await newObservationId(tester, before);
      await waitToastGone(tester);
      await tapQa(tester, 'shell.nav.mine');
      await tapQa(tester, 'mine.item.$id');
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectTextIn(tester, 'obs_detail.location_source', contains('carte'));
      await waitFor(tester, byQa('obs_detail.photo.0'));
      expect(byQa('obs_detail.photo.1'), findsNothing);
    });
    qaFinish();
  });
}
