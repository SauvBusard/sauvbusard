import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sauvbusard/core/device/location_service.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

double kilometres(String text) {
  final m = RegExp(r'(\d+(?:[.,]\d+)?)\s*(km|m)\b').firstMatch(text)!;
  final value = double.parse(m.group(1)!.replaceAll(',', '.'));
  return m.group(2) == 'km' ? value : value / 1000;
}

void main() {
  initBinding();

  testWidgets('P09 Rejoindre une observation', (tester) async {
    final ids = loadIds();
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');
    late double before;

    await qaStep(tester, 'P09.01', 'Détail OBS_BRUNO_PUBLIC puis Rejoindre', () async {
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, const LatLng(48.699, 5.905));
      await tapQa(tester, 'obs_detail.join');
      await waitFor(tester, byQa('join.screen'));
      await waitFor(tester, byQa('join.bearing'));
      await expectTextIn(tester, 'join.distance', matches(RegExp(r'\d')));
      before = kilometres(textIn(tester, 'join.distance'));
      expect(before, closeTo(2.4, 0.2));
    });

    await qaStep(tester, 'P09.02', 'Rapprocher le GPS de 1 km', () async {
      fakeLocation(tester).setPosition(
        const GeoFix(lat: 48.68798, lon: 5.89629, accuracyM: 8),
      );
      final deadline = DateTime.now().add(qaWait());
      while ((before - kilometres(textIn(tester, 'join.distance'))).abs() < 0.8) {
        if (DateTime.now().isAfter(deadline)) {
          fail('distance inchangée : ${textIn(tester, 'join.distance')}');
        }
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(before - kilometres(textIn(tester, 'join.distance')), closeTo(1.0, 0.25));
    });

    await qaStep(tester, 'P09.03', 'Ouvrir dans l\'app de navigation', () async {
      await tapQa(tester, 'join.open_external');
      await waitFor(tester, byQa('join.external_opened'));
      await expectTextIn(tester, 'join.external_opened', contains('Navigation externe ouverte'));
      final uri = externalNavigator(tester).last.toString();
      expect(uri, contains('48.69900'));
      expect(uri, contains('5.90500'));
    });

    await qaStep(tester, 'P09.04', 'OBS_BRUNO_SENSIBLE : position floutée', () async {
      if (byQa('map.popup.close').evaluate().isNotEmpty) await tapQa(tester, 'map.popup.close');
      final blurred = await pointOnServer(tester, 'alice@example.test', '/api/v1/observations/${ids['OBS_BRUNO_SENSIBLE']}');
      await openObservationFromMap(tester, ids['OBS_BRUNO_SENSIBLE']!, blurred, zoom: 18);
      await expectTextIn(tester, 'obs_detail.precision', contains('Position floutée (~5 km)'));
      await expectAbsent(tester, 'obs_detail.join');
      await expectAbsent(tester, 'obs_detail.notes');
    });
    qaFinish();
  });
}
