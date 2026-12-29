import 'dart:convert';
import 'dart:io';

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
    await loginAs(tester, 'obs_alice');
    late double before;

    await qaStep(tester, 'P09.01', 'Détail OBS_BRUNO_PUBLIC puis Rejoindre', () async {
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, const LatLng(48.699, 5.905));
      expect(
        tester.getTopLeft(byQa('obs_detail.join')).dy,
        lessThan(tester.getTopLeft(byQa('obs_detail.coordinates_copy')).dy),
      );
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

    await qaStep(tester, 'P09.04', 'OBS_BRUNO_SENSIBLE : position exacte, itinéraire et notes visibles', () async {
      if (byQa('map.popup.close').evaluate().isNotEmpty) await tapQa(tester, 'map.popup.close');
      final sensitive = await pointOnServer(tester, 'obs_alice', '/api/v1/observations/${ids['OBS_BRUNO_SENSIBLE']}');
      await openObservationFromMap(tester, ids['OBS_BRUNO_SENSIBLE']!, sensitive, zoom: 18);
      await expectTextIn(tester, 'obs_detail.precision', contains('Position exacte'));
      await revealQa(tester, 'obs_detail.join');
      await expectTextIn(tester, 'obs_detail.notes', contains('secteur sensible'));
    });
    await qaStep(tester, 'P09.05', 'Rejoindre directement depuis l\'aperçu de la carte', () async {
      await goBack(tester);
      await waitFor(tester, byQa('map.view'));
      await selectMarkerOnMap(tester, ids['OBS_BRUNO_PUBLIC']!, const LatLng(48.699, 5.905));
      await tapQa(tester, 'map.popup.join');
      await waitFor(tester, byQa('join.screen'));
      await waitFor(tester, byQa('join.bearing'));
      await expectTextIn(tester, 'join.distance', matches(RegExp(r'\d')));
    });

    await qaStep(tester, 'P09.06', 'Rejoindre un nid depuis l\'aperçu de la carte', () async {
      final dataset = jsonDecode(File('${Directory.current.path}/../qa/seed/dataset.json').readAsStringSync()) as Map<String, dynamic>;
      final bruno = (dataset['nests'] as List).cast<Map<String, dynamic>>().firstWhere((n) => n['id'] == ids['NEST_BRUNO']);
      await goBack(tester);
      await waitFor(tester, byQa('map.view'));
      await selectMarkerOnMap(
        tester,
        ids['NEST_BRUNO']!,
        LatLng((bruno['lat'] as num).toDouble(), (bruno['lon'] as num).toDouble()),
        zoom: 16,
      );
      await tapQa(tester, 'map.popup.join');
      await waitFor(tester, byQa('join.screen'));
      await waitFor(tester, byQa('join.bearing'));
      await expectTextIn(tester, 'join.distance', matches(RegExp(r'\d')));
    });
    qaFinish();
  });
}
