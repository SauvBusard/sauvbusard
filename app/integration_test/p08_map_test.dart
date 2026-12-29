import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:sauvbusard/core/ui/map_tiles.dart' show Basemap;
import 'package:sauvbusard/core/ui/ui.dart' show SbPressable;

import 'support/harness.dart';
import 'support/qa_step.dart';

({int observations, int nests}) counts(WidgetTester tester) {
  final m = RegExp(r'Observations : (\d+) · Nids : (\d+)').firstMatch(textIn(tester, 'map.count'));
  return (observations: int.parse(m!.group(1)!), nests: int.parse(m.group(2)!));
}

Future<({int observations, int nests})> countsAfter(
  WidgetTester tester,
  bool Function(({int observations, int nests}) c) accept,
) async {
  final deadline = DateTime.now().add(qaWait());
  while (true) {
    await tester.pump(const Duration(milliseconds: 150));
    final c = counts(tester);
    if (accept(c)) return c;
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('Compteur inattendu : ${c.observations} obs, ${c.nests} nids');
    }
  }
}

SbPressable _pressable(WidgetTester tester, String key) =>
    tester.widget<SbPressable>(find.descendant(of: byQa(key), matching: find.byType(SbPressable)).first);

String semanticsLabelOf(WidgetTester tester, String key) => _pressable(tester, key).semanticLabel ?? '';

void main() {
  initBinding();

  testWidgets('P08 Carte communautaire, légende, filtres', (tester) async {
    final ids = loadIds();
    final dataset = jsonDecode(File('${Directory.current.path}/../qa/seed/dataset.json').readAsStringSync()) as Map<String, dynamic>;
    final protectedNests = (dataset['nests'] as List).where((n) => (n as Map)['status'] == 'protected' && n['species'] != 'pygargus').length;
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    late ({int observations, int nests}) initial;

    await qaStep(tester, 'P08.01', 'Onglet Carte : marqueurs et regroupement', () async {
      await tapQa(tester, 'shell.nav.map');
      await waitFor(tester, byQa('map.view'));
      await waitFor(tester, byQa('app.partner_logo'));
      await waitFor(tester, byQa('map.count'));
      await expectTextIn(tester, 'map.count', matches(RegExp(r'Observations : \d{3}')));
      initial = counts(tester);
      expect(initial.observations, greaterThan(0));
      expect(initial.nests, greaterThan(0));
      await waitFor(tester, byQa('map.cluster'));
      await focusMap(tester, const LatLng(48.6812, 5.8902), 16);
      await waitFor(tester, byQaPrefix('map.marker.'));
      await focusMap(tester, const LatLng(48.69, 6.18), 9);
      await waitFor(tester, byQa('map.cluster'));
    });

    await qaStep(tester, 'P08.02', 'Ouvrir la légende', () async {
      await tapQa(tester, 'map.legend.toggle');
      await waitFor(tester, byQa('map.legend.panel'));
      for (final status in ['suspected', 'located', 'marked', 'protected', 'fledged', 'fledged_cleared', 'failed_protected', 'failed']) {
        await revealQa(tester, 'map.layer.nest_status.$status');
      }
      expect(byQa('map.layer.blur_cells'), findsNothing);
      await revealQa(tester, 'map.filter.period.all');
      await revealQa(tester, 'map.layer.sectors');
      for (final status in ['Nid supposé', 'Nid localisé', 'Protégé', 'Nid en échec']) {
        expect(find.descendant(of: byQa('map.legend.panel'), matching: find.textContaining(status)), findsWidgets, reason: status);
      }
      await revealQa(tester, 'map.layer.species.pygargus');
      final legend = textIn(tester, 'map.legend.panel');
      for (final label in ['Busard cendré', 'Busard Saint-Martin', 'Busard des roseaux', 'Busard pâle', 'Busard de Maillard', 'Busard indéterminé']) {
        expect(legend, contains(label));
      }
      for (final symbol in ['Symboles', 'Nid : coupe', 'Étoile : votre saisie', 'pas encore envoyée']) {
        expect(legend, contains(symbol));
      }

    });

    await qaStep(tester, 'P08.03', 'Décocher Busard cendré', () async {
      await tapQa(tester, 'map.layer.species.pygargus');
      final after = await countsAfter(tester, (c) => c.observations < initial.observations);
      expect(after.observations, lessThan(initial.observations));
    });

    await qaStep(tester, 'P08.04', 'Décocher les nids puis cocher Protégé', () async {
      await tapQa(tester, 'map.layer.nests');
      await countsAfter(tester, (c) => c.nests == 0);
      await tapQa(tester, 'map.layer.nest_status.protected');
      await countsAfter(tester, (c) => c.nests == protectedNests);
    });

    await qaStep(tester, 'P08.05', 'Légende : activer Secteurs', () async {
      await tapQa(tester, 'map.layer.sectors');
      await tester.pump(const Duration(milliseconds: 500));
      await tapQa(tester, 'map.legend.close');
      await waitGone(tester, byQa('map.legend.panel'));
      await waitFor(tester, byQa('map.legend.toggle'));
      await zoomMap(tester, -1);
      expect(find.text('Secteur Nord (test)'), findsWidgets);
    });

    await qaStep(tester, 'P08.06', 'Filtres de période', () async {
      await tapQa(tester, 'map.legend.toggle');
      await waitFor(tester, byQa('map.legend.panel'));
      var previous = counts(tester);
      await tapQa(tester, 'map.filter.period.30d');
      final d30 = await countsAfter(tester, (c) => c != previous);
      previous = d30;
      await tapQa(tester, 'map.filter.period.season');
      final season = await countsAfter(tester, (c) => c != previous);
      previous = season;
      await tapQa(tester, 'map.filter.dates');
      await pickDate(tester, 'map.filter.date_from', '01/05/2026');
      await pickDate(tester, 'map.filter.date_to', '31/05/2026');
      await countsAfter(tester, (c) => c != previous);
      await tapQa(tester, 'map.filter.date_from.clear');
      await tapQa(tester, 'map.filter.date_to.clear');
      await tapQa(tester, 'map.legend.close');
      await waitGone(tester, byQa('map.legend.panel'));
    });

    await qaStep(tester, 'P08.07', 'Fond Photo puis Plan en un appui', () async {
      expect(semanticsLabelOf(tester, 'map.layers.quick'), contains('Photo aérienne'));
      await tapQa(tester, 'map.layers.quick');
      await waitFor(tester, find.byKey(const ValueKey(Basemap.ortho)));
      expect(semanticsLabelOf(tester, 'map.layers.quick'), contains('Plan'));
      await tapQa(tester, 'map.layers.quick');
      await waitFor(tester, find.byKey(const ValueKey(Basemap.plan)));
      await waitFor(tester, byQa('map.view'));
    });

    await qaStep(tester, 'P08.08', 'Appuyer OBS_BRUNO_PUBLIC', () async {
      await tapQa(tester, 'map.legend.toggle');
      await tapQa(tester, 'map.layer.species.pygargus');
      await tapQa(tester, 'map.filter.period.all');
      await tapQa(tester, 'map.legend.close');
      await waitGone(tester, byQa('map.legend.panel'));
      await selectMarkerOnMap(tester, ids['OBS_BRUNO_PUBLIC']!, const LatLng(48.699, 5.905));
      final popup = textIn(tester, 'map.popup');
      expect(popup, contains('Busard cendré'));
      expect(popup, contains('01/06/2026'));
      expect(popup, contains('obs_bruno'));
      expect(popup, isNot(contains('Score')));
      expect(popup, contains('indice 1'));
      expect(popup, isNot(contains('exacte')));
      expect(byQa('map.popup.join'), findsOneWidget);
    });

    await qaStep(tester, 'P08.09', 'Voir', () async {
      await tapQa(tester, 'map.popup.open');
      await waitFor(tester, byQa('obs_detail.screen'));
      await goBack(tester);
      await waitFor(tester, byQa('map.view'));
    });

    await qaStep(tester, 'P08.10', 'Ma position', () async {
      await expectAbsent(tester, 'map.my_location');
      await tapQa(tester, 'map.popup.close');
      await waitGone(tester, byQa('map.popup'));
      await tapQa(tester, 'map.my_location');
      await tester.pump(const Duration(milliseconds: 800));
      final camera = mapCamera(tester);
      expect(camera.center.latitude, closeTo(48.68, 0.0005));
      expect(camera.center.longitude, closeTo(5.89, 0.0005));
    });

    await qaStep(tester, 'P08.11', 'API : secteurs refusés sans compte', () async {
      final (status, body) = await QaApi().raw(tester, 'GET', '/api/v1/sectors', authenticated: false);
      expect(status, 401);
      expect((body as Map)['code'], 'unauthorized');
    });
    await qaStep(tester, 'P08.12', 'Fermer la légende par gestes', () async {
      Future<void> open() async {
        await tapQa(tester, 'map.legend.toggle');
        await waitFor(tester, byQa('map.legend.panel'));
        await waitFor(tester, byQa('map.legend.handle'));
      }

      await open();
      await tester.drag(byQa('map.legend.handle'), const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 400));
      final close = tester.getRect(byQa('map.legend.close'));
      expect(close.top, greaterThanOrEqualTo(0));
      for (final key in ['map.count', 'map.layer.species.pygargus', 'map.layer.nests']) {
        expect(tester.getRect(byQa(key)).overlaps(close), isFalse, reason: key);
      }
      await tester.fling(byQa('map.legend.handle'), const Offset(0, 600), 2000);
      await waitGone(tester, byQa('map.legend.panel'));
      await waitFor(tester, byQa('map.legend.toggle'));

      await open();
      final sheetTop = tester.getRect(byQa('map.legend.handle')).top;
      await tester.tapAt(Offset(20, sheetTop - 60));
      await waitGone(tester, byQa('map.legend.panel'));
      await waitFor(tester, byQa('map.legend.toggle'));

      await open();
      await tester.binding.handlePopRoute();
      await waitGone(tester, byQa('map.legend.panel'));
      expect(byQa('map.view'), findsOneWidget);
      await waitFor(tester, byQa('map.legend.toggle'));
    });

    await qaStep(tester, 'P08.13', 'Actualiser depuis la puce de fraîcheur', () async {
      await tapQa(tester, 'map.refresh');
      await waitFor(tester, byQa('map.view'));
      await waitFor(tester, byQa('map.refresh'));
      await waitFor(tester, byQa('map.cluster'));
    });

    await qaStep(tester, 'P08.14', 'Filtres qui masquent tout, puis réinitialiser', () async {
      await tapQa(tester, 'map.legend.toggle');
      await waitFor(tester, byQa('map.legend.panel'));
      for (final species in ['pygargus', 'cyaneus', 'aeruginosus', 'macrourus', 'maillardi', 'unknown']) {
        final key = 'map.layer.species.$species';
        await revealQa(tester, key);
        await tapQa(tester, key);
      }
      await countsAfter(tester, (c) => c.observations == 0 && c.nests == 0);
      await tapQa(tester, 'map.legend.close');
      await waitGone(tester, byQa('map.legend.panel'));
      await waitFor(tester, byQa('map.filtered_empty'));
      await tapQa(tester, 'map.filtered_empty.reset');
      await waitGone(tester, byQa('map.filtered_empty'));
      await countsAfter(tester, (c) => c.observations > 0);
    });

    await qaStep(tester, 'P08.15', 'Marqueur touché : aperçu sans commandes', () async {
      await selectMarkerOnMap(tester, ids['OBS_BRUNO_PUBLIC']!, const LatLng(48.699, 5.905));
      await waitFor(tester, byQa('map.popup'));
      await expectAbsent(tester, 'map.layers.quick');
      await expectAbsent(tester, 'map.my_location');
      await tapQa(tester, 'map.popup.close');
      await waitGone(tester, byQa('map.popup'));
      await waitFor(tester, byQa('map.layers.quick'));
    });

    await qaStep(tester, 'P08.16', 'Écran haute densité : tuiles retina', () async {
      final logical = tester.view.physicalSize / tester.view.devicePixelRatio;
      tester.view
        ..devicePixelRatio = 2.6
        ..physicalSize = logical * 2.6;
      await tester.pump();
      for (final basemap in [Basemap.ortho, Basemap.plan]) {
        await tapQa(tester, 'map.layers.quick');
        await waitFor(tester, find.byKey(ValueKey(basemap)));
        final layer = tester.widget<TileLayer>(find.byKey(ValueKey(basemap)));
        expect(layer.resolvedRetinaMode, RetinaMode.simulation);
        expect(layer.maxNativeZoom + layer.zoomOffset, basemap == Basemap.plan ? 19 : 18);
      }
      tester.view
        ..resetDevicePixelRatio()
        ..resetPhysicalSize();
      await tester.pump();
      await waitFor(tester, byQa('map.view'));
    });
    qaFinish();
  });
}
