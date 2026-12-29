import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/ui/ui.dart' show sbDefaultBadgeKey;

import 'support/harness.dart';
import 'support/qa_step.dart';

const _statuses = [
  'suspected',
  'located',
  'marked',
  'protected',
  'fledged',
  'fledged_cleared',
  'failed_protected',
  'failed',
];

Finder _defaultMark(String key) =>
    find.byKey(sbDefaultBadgeKey, skipOffstage: false);

Future<void> transition(WidgetTester tester, String status) async {
  await tapQa(tester, 'nest_detail.transition.$status');
  tick(tester);
  await tapQa(tester, 'nest_detail.transition.confirm');
  await waitGone(tester, byQa('nest_detail.transition.confirm'));
}

Future<void> expectField(WidgetTester tester, String key, Matcher matcher) async {
  await revealQa(tester, key);
  final deadline = DateTime.now().add(qaWait());
  while (!matcher.matches(fieldValue(tester, key), <dynamic, dynamic>{}) &&
      DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  expect(fieldValue(tester, key), matcher, reason: key);
}

Future<void> openEdit(WidgetTester tester) async {
  await tapQa(tester, 'nest_detail.edit');
  await waitFor(tester, byQa('nest_form.screen'));
}

Future<void> saveForm(WidgetTester tester) async {
  tick(tester);
  await tapQa(tester, 'nest_form.save');
  await waitFor(tester, byQa('nest_detail.screen'));
}

void main() {
  initBinding();

  testWidgets('P12 Fiche de nid : cycle complet', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');

    await qaStep(tester, 'P12.01', 'Onglet Nids puis « + Nid »', () async {
      await tapQa(tester, 'shell.nav.nests');
      await tapQa(tester, 'nests.new');
      await waitFor(tester, byQa('nest_form.screen'));
      await waitFor(tester, byQa('nest_form.location'));
      await expectTextIn(tester, 'nest_form.status', contains('Nid supposé'));
      expect(_defaultMark('nest_form.status'), findsAtLeastNWidgets(2));
      expect(byQa('nest_form.required_hint'), findsOneWidget);
      await expectTextIn(
        tester,
        'nest_form.species',
        contains('Indéterminé'),
      );
      expect(_defaultMark('nest_form.species'), findsAtLeastNWidgets(3));
      await revealQa(tester, 'nest_form.sheet_type');
      await expectTextIn(
        tester,
        'nest_form.sheet_type',
        contains('Couple cantonné'),
      );
      expect(_defaultMark('nest_form.sheet_type'), findsAtLeastNWidgets(3));
      await expectTextIn(
        tester,
        'nest_form.nest_type',
        contains('Nid naturel'),
      );
      await revealQa(tester, 'nest_form.protection_method');
      await expectTextIn(
        tester,
        'nest_form.protection_method',
        allOf(contains('Aucune protection'), contains('par défaut')),
      );
      await revealQa(tester, 'nest_form.farmer_agreement');
      await expectTextIn(
        tester,
        'nest_form.farmer_agreement',
        contains('En attente'),
      );
      expect(_defaultMark('nest_form.farmer_agreement'), findsAtLeastNWidgets(3));
      await revealQa(tester, 'nest_form.location');
      await expectTextIn(
        tester,
        'nest_form.location',
        contains('48.68000, 5.89000'),
      );
    });

    await qaStep(tester, 'P12.01b', 'Commune et lieu-dit remplis depuis la position, saisie gardée', () async {
      await expectTextIn(tester, 'nest_form.commune', contains('Toul (54200)'));
      await expectTextIn(tester, 'nest_form.commune.detail', equals('Meurthe-et-Moselle · Grand Est · INSEE 54528'));
      await expectTextIn(tester, 'nest_form.commune.auto', contains('Rempli depuis la position'));
      await expectField(tester, 'nest_form.lieu_dit', equals('Place Pont des Cordeliers'));
      await expectField(tester, 'nest_form.local_code', matches(RegExp(r'^Toul-\d\d-\d+$')));
      await enterQa(tester, 'nest_form.lieu_dit', 'Mon champ');
      fakeLocation(tester).setPosition(const GeoFix(lat: 48.735, lon: 5.82, accuracyM: 8));
      await tapQa(tester, 'nest_form.location.gps');
      await expectTextIn(tester, 'nest_form.commune', contains('Lagney (54200)'));
      await expectField(tester, 'nest_form.lieu_dit', equals('Mon champ'));
      await tapQa(tester, 'nest_form.place.fill');
      await expectField(tester, 'nest_form.lieu_dit', equals('les Plantes'));
      fakeLocation(tester).setPosition(const GeoFix(lat: 48.68, lon: 5.89, accuracyM: 8));
      await tapQa(tester, 'nest_form.location.gps');
      await expectTextIn(tester, 'nest_form.commune', contains('Toul (54200)'));
      await expectTextIn(tester, 'nest_form.location', contains('48.68000, 5.89000'));
    });

    await qaStep(
      tester,
      'P12.01c',
      'Libellés clairs, aide « ? » et glossaire',
      () async {
        await revealQa(tester, 'nest_form.sheet_type.option.CPL');
        await expectTextIn(
          tester,
          'nest_form.sheet_type.option.CPL',
          allOf(
            contains('Couple cantonné (sans œufs ni poussins)'),
            contains('CPL'),
          ),
        );
        await revealQa(tester, 'nest_form.nest_type.option.care_center');
        await expectTextIn(
          tester,
          'nest_form.nest_type.option.care_center',
          contains('Centre de soins'),
        );
        await expectTextIn(
          tester,
          'nest_form.nest_type.option.hack',
          contains('Élevage au taquet'),
        );
        await expectTextIn(
          tester,
          'nest_form.nest_type.option.host',
          contains('Nid d\'accueil'),
        );
        await tapQa(tester, 'nest_form.nest_type.help');
        await waitFor(tester, byQa('field_help.sheet'));
        await expectTextIn(
          tester,
          'field_help.sheet',
          allOf(contains('Élevage au taquet'), contains('sans contact humain')),
        );
        await tapQa(tester, 'field_help.glossary');
        await waitFor(tester, byQa('glossary.screen'));
        await enterQa(tester, 'glossary.search', 'taquet');
        await waitFor(tester, byQa('glossary.entry.nest_type.hack'));
        await expectTextIn(
          tester,
          'glossary.entry.nest_type.hack',
          contains('Élevage au taquet'),
        );
        await goBack(tester);
        await waitFor(tester, byQa('nest_form.screen'));
      },
    );

    await qaStep(tester, 'P12.01d', 'Aucun code brut dans la fiche', () async {
      await revealQa(tester, 'nest_form.laying_code.option.OBS');
      await expectTextIn(
        tester,
        'nest_form.laying_code.option.OBS',
        contains('Œufs vus et comptés'),
      );
      await expectTextIn(
        tester,
        'nest_form.laying_code.option.DED',
        contains('Nombre déduit (d\'après les poussins, les coquilles…)'),
      );
      const bare = {
        'NID',
        'OBS',
        'DED',
        'CAG',
        'CGT',
        'NON',
        'JAL',
        'BOT',
        'CEL',
        'INJ',
        'NTM',
        'CANM',
        'AUT',
        'BLE',
      };
      final shown = [
        for (final w in tester.widgetList<Text>(
          find.byType(Text, skipOffstage: false),
        ))
          (w.data ?? w.textSpan?.toPlainText() ?? '').trim(),
      ];
      expect(shown.where(bare.contains), isEmpty);
      expect(
        find.textContaining(
          'Nombre d\'œufs : comment le savez-vous ?',
          findRichText: true,
          skipOffstage: false,
        ),
        findsWidgets,
      );
    });

    await qaStep(
      tester,
      'P12.01e',
      'Fermer garde la saisie, reprise avec « Abandonner »',
      () async {
        await chooseOption(tester, 'nest_form.species', 'pygargus');
        await tapQa(tester, 'shell.close');
        await waitGone(tester, byQa('nest_form.screen'));
        await tapQa(tester, 'nests.new');
        await waitFor(tester, byQa('nest_form.screen'));
        await waitFor(tester, byQa('nest_form.draft.notice'));
        await expectTextIn(
          tester,
          'nest_form.draft.notice',
          contains('en cours reprise'),
        );
        await expectTextIn(
          tester,
          'nest_form.species',
          contains('Cendré'),
        );
        await revealQa(tester, 'nest_form.location');
        await expectTextIn(
          tester,
          'nest_form.location',
          contains('48.68000, 5.89000'),
        );
        await tapQa(tester, 'nest_form.draft.discard');
        await tapQa(tester, 'nest_form.draft.keep');
        await waitFor(tester, byQa('nest_form.draft.notice'));
      },
    );

    await qaStep(tester, 'P12.02', 'Renseigner la fiche et enregistrer', () async {
      await chooseOption(tester, 'nest_form.species', 'pygargus');
      await tapQa(tester, 'nest_form.commune');
      await enterQa(tester, 'nest_form.commune.search', 'epin');
      await expectTextIn(tester, 'nest_form.commune.option.88160', contains('Épinal (88000)'));
      await enterQa(tester, 'nest_form.commune.search', '54200');
      await tapQa(tester, 'nest_form.commune.option.54528');
      await expectTextIn(tester, 'nest_form.commune.detail', endsWith('INSEE 54528'));
      expect(byQa('nest_form.commune_insee'), findsNothing);
      await enterQa(tester, 'nest_form.lieu_dit', 'Le Grand Champ');
      await enterQa(tester, 'nest_form.local_code', 'A-01');
      await chooseOption(tester, 'nest_form.habitat', 'BLE', viaSheet: true);
      await expectTextIn(tester, 'nest_form.habitat', contains('Blé (non barbu)'));
      await saveForm(tester);
      await expectTextIn(tester, 'nest_detail.status', contains('Nid supposé'));
      await expectTextIn(tester, 'nest_detail.next_action', contains('Passer au drone'));
      await expectTextIn(tester, 'nest_detail.national_code', contains('26CP54528A'));
    });

    await qaStep(tester, 'P12.03', 'Transitions possibles', () async {
      await revealQa(tester, 'nest_detail.next_step');
      expect(
        tester.getTopLeft(byQa('nest_detail.next_step')).dy,
        lessThan(tester.getTopLeft(byQa('nest_detail.lifecycle')).dy),
      );
      await revealQa(tester, 'nest_detail.directions');
      expect(byQa('nest_detail.coordinates'), findsOneWidget);
      expect(byQa('nest_detail.edit'), findsOneWidget);
      await revealQa(tester, 'nest_detail.status');
      for (final status in _statuses) {
        final key = 'nest_detail.transition.$status';
        if (status == 'located' || status == 'failed') {
          await revealQa(tester, key);
        } else {
          expect(byQa(key), findsNothing, reason: key);
        }
      }
    });

    await qaStep(tester, 'P12.03b', 'Changement de statut annulable', () async {
      await transition(tester, 'located');
      await expectTextIn(
        tester,
        'nest_detail.toast',
        contains('Statut passé à « Nid localisé »'),
      );
      expect(byQa('nest_detail.undo'), findsOneWidget);
    });

    await qaStep(tester, 'P12.03c', 'Coordonnées copiables', () async {
      await revealQa(tester, 'nest_detail.coordinates');
      await tester.longPress(byQa('nest_detail.coordinates'));
      await expectTextIn(tester, 'nest_detail.toast', contains('Coordonnées copiées'));
    });

    await qaStep(tester, 'P12.04', 'Nid localisé', () async {
      await expectTextIn(
        tester,
        'nest_detail.status',
        contains('Nid localisé'),
      );
      await expectTextIn(
        tester,
        'nest_detail.next_action',
        contains('Poser un jalon, prévenir l\'agriculteur'),
      );
    });

    await qaStep(
      tester,
      'P12.05',
      'Drone, accord de l\'agriculteur, jalons',
      () async {
        await openEdit(tester);
        await setSwitch(tester, 'nest_form.drone_used', true);
        await enterQa(tester, 'nest_form.drone_flights', '2');
        await chooseOption(tester, 'nest_form.farmer_agreement', 'yes');
        await pickDate(tester, 'nest_form.farmer_contacted_on', '14/06/2026');
        await enterQa(tester, 'nest_form.farmer_contact', 'Agriculteur Fictif');
        await setSwitch(tester, 'nest_form.stakes', true);
        await saveForm(tester);
        await expectTextIn(
          tester,
          'nest_detail.farmer_contact',
          contains('Agriculteur Fictif'),
        );
      },
    );

    await qaStep(tester, 'P12.06', 'Transition Nid jalonné', () async {
      await transition(tester, 'marked');
      await expectTextIn(tester, 'nest_detail.status', contains('Nid jalonné'));
      await expectTextIn(
        tester,
        'nest_detail.next_action',
        contains('Poser un enclos'),
      );
    });

    await qaStep(tester, 'P12.07', 'Protection et déplacements', () async {
      await openEdit(tester);
      await chooseOption(
        tester,
        'nest_form.protection_method',
        'CAG',
        viaSheet: true,
      );
      await pickDate(tester, 'nest_form.protection_installed_on', '15/06/2026');
      await tapQa(tester, 'nest_form.move.add');
      await enterQa(tester, 'nest_form.move.0', '15');
      await tapQa(tester, 'nest_form.move.add');
      await enterQa(tester, 'nest_form.move.1', '20');
      await expectTextIn(tester, 'nest_form.moves_total', contains('35 m'));
      await saveForm(tester);
    });

    await qaStep(tester, 'P12.08', 'Transition Protégé', () async {
      await transition(tester, 'protected');
      await expectTextIn(tester, 'nest_detail.status', contains('Protégé'));
      await expectTextIn(
        tester,
        'nest_detail.next_action',
        contains('Contrôler régulièrement'),
      );
    });

    await qaStep(tester, 'P12.09', 'Ajouter une visite', () async {
      await tapQa(tester, 'nest_detail.visit.add');
      await waitFor(tester, byQa('visit_form.screen'));
      await enterQa(tester, 'visit_form.eggs_seen', '7');
      await waitFor(tester, byQa('visit_form.eggs_seen.warning'));
      await enterQa(tester, 'visit_form.eggs_seen', '4');
      await waitGone(tester, byQa('visit_form.eggs_seen.warning'));
      await enterQa(tester, 'visit_form.chicks_seen', '0');
      await enterQa(tester, 'visit_form.notes', 'Couvaison en cours');
      tick(tester);
      await tapQa(tester, 'visit_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      await revealQa(tester, 'nest_detail.visit.0');
      await expectTextIn(
        tester,
        'nest_detail.visit.0',
        allOf(contains('15/06/2026'), contains('×4')),
      );
    });

    await qaStep(tester, 'P12.10', 'Ajouter un poussin', () async {
      await tapQa(tester, 'nest_detail.chick.add');
      await waitFor(tester, byQa('chick_form.screen'));
      await enterQa(tester, 'chick_form.ring_number', 'frp-0100');
      await enterQa(tester, 'chick_form.weight_g', '0');
      await waitFor(tester, byQa('chick_form.weight_g.error'));
      await waitFor(tester, byQa('chick_form.validation_error'));
      await enterQa(tester, 'chick_form.weight_g', '250');
      await waitGone(tester, byQa('chick_form.weight_g.error'));
      await chooseOption(tester, 'chick_form.sex', 'female_probable');
      await enterQa(tester, 'chick_form.wing_mm', '98');
      await pickDate(tester, 'chick_form.ringed_on', '15/06/2026');
      await expectTextIn(
        tester,
        'chick_form.age_preview',
        allOf(contains('14 jours'), contains('01/06/2026')),
      );
      tick(tester);
      await tapQa(tester, 'chick_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      await revealQa(tester, 'nest_detail.chick.0');
      await expectTextIn(tester, 'nest_detail.chick.0', contains('FRP-0100'));
    });

    await qaStep(tester, 'P12.10b', 'Enregistrer et poussin suivant', () async {
      await tapQa(tester, 'nest_detail.chick.add');
      await waitFor(tester, byQa('chick_form.screen'));
      await enterQa(tester, 'chick_form.ring_number', 'FRP-0100');
      await waitFor(tester, byQa('chick_form.ring_number.warning'));
      await enterQa(tester, 'chick_form.ring_number', 'FRP-0101');
      await waitGone(tester, byQa('chick_form.ring_number.warning'));
      await enterQa(tester, 'chick_form.wing_mm', '98');
      tick(tester);
      await tapQa(tester, 'chick_form.save_next');
      await waitFor(tester, find.text('Poussin enregistré'));
      await waitFor(tester, find.text('FRP-0102'));
      expect(byQa('chick_form.screen'), findsOneWidget);
      await tapQa(tester, 'shell.close');
      await waitFor(tester, byQa('nest_detail.screen'));
    });

    await qaStep(tester, 'P12.11', 'Envols et moisson', () async {
      await openEdit(tester);
      await enterQa(tester, 'nest_form.chicks_max', '3');
      await enterQa(tester, 'nest_form.fledged_before_harvest', '2');
      await enterQa(tester, 'nest_form.fledged_after_harvest', '1');
      await pickDate(tester, 'nest_form.fledging_on', '30/06/2026');
      await pickDate(tester, 'nest_form.harvest_on', '10/07/2026');
      await chooseOption(tester, 'nest_form.harvest_precision', 'before');
      await expectTextIn(tester, 'nest_form.fledged_total', contains('3'));
      await saveForm(tester);
    });

    await qaStep(
      tester,
      'P12.12',
      'Jeunes à l\'envol puis enclos retiré',
      () async {
        await transition(tester, 'fledged');
        await expectTextIn(
          tester,
          'nest_detail.status',
          contains('Jeunes à l\'envol'),
        );
        await transition(tester, 'fledged_cleared');
        await expectTextIn(
          tester,
          'nest_detail.status',
          contains('Envol, enclos retiré'),
        );
        await expectTextIn(
          tester,
          'nest_detail.next_action',
          contains('Fiche prête à exporter'),
        );
        await revealQa(tester, 'nest_detail.status');
        for (final status in _statuses) {
          expect(
            byQa('nest_detail.transition.$status'),
            findsNothing,
            reason: status,
          );
        }
      },
    );

    await qaStep(tester, 'P12.13', 'Historique', () async {
      await revealQa(tester, 'nest_detail.history');
      await tapQa(tester, 'nest_detail.history');
      await tester.pump(const Duration(milliseconds: 400));
      await revealQa(tester, 'nest_detail.history.5');
      expect(byQa('nest_detail.history.6'), findsNothing);
      final dated = RegExp(r'\d{2}/\d{2}/\d{4}');
      for (var i = 0; i < 6; i++) {
        await expectTextIn(tester, 'nest_detail.history.$i', matches(dated));
      }
      await tester.tapAt(const Offset(8, 8));
      await tester.pump(const Duration(milliseconds: 400));
      expect(byQa('nest_detail.history.0'), findsNothing);
    });

    await qaStep(tester, 'P12.14', 'Valeur inhabituelle : 12 œufs', () async {
      await openEdit(tester);
      await enterQa(tester, 'nest_form.eggs_count', '12');
      await revealQa(tester, 'nest_form.warning');
      await expectTextIn(
        tester,
        'nest_form.warning',
        contains('1 valeur inhabituelle'),
      );
      await expectTextIn(
        tester,
        'nest_form.eggs_count.warning',
        contains('Valeur inhabituelle'),
      );
      expect(await enabled(tester, 'nest_form.save'), isTrue);
    });

    await qaStep(
      tester,
      'P12.14b',
      'Puces de saut, dates vides, aile hors table',
      () async {
        const targets = {
          'essential': 'nest_form.species',
          'sheet': 'nest_form.sheet_type',
          'dates': 'nest_form.pair_found_on',
          'laying': 'nest_form.laying_code',
          'chicks': 'nest_form.chicks_dead_in_nest',
          'protection': 'nest_form.stakes',
          'adults': 'nest_form.male_identity',
          'farmer': 'nest_form.farmer_agreement',
          'remarks': 'nest_form.remarks',
        };
        for (final entry in targets.entries) {
          await tapQa(tester, 'nest_form.jump.${entry.key}');
          await tester.pump(const Duration(milliseconds: 600));
          final box = tester.getRect(byQa(entry.value).first);
          final screen =
              tester.view.physicalSize / tester.view.devicePixelRatio;
          expect(box.top, lessThan(screen.height), reason: entry.value);
          expect(box.bottom, greaterThan(0), reason: entry.value);
        }
        await tapQa(tester, 'nest_form.jump.dates');
        await tester.pump(const Duration(milliseconds: 600));
        await expectTextIn(
          tester,
          'nest_form.first_visit_on',
          contains('Non renseignée'),
        );
        await tapQa(tester, 'nest_form.jump.farmer');
        expect(find.textContaining('Jamais exporté'), findsWidgets);
        await saveForm(tester);
        await tapQa(tester, 'nest_detail.chick.add');
        await waitFor(tester, byQa('chick_form.screen'));
        await enterQa(tester, 'chick_form.wing_mm', '300');
        await waitFor(tester, byQa('chick_form.age_preview'));
        await expectTextIn(
          tester,
          'chick_form.age_preview',
          contains('Hors de la table'),
        );
        await tapQa(tester, 'shell.close');
        await waitGone(tester, byQa('chick_form.screen'));
        await waitFor(tester, byQa('nest_detail.screen'));
        await tapQa(tester, 'nest_detail.chick.add');
        await waitFor(tester, byQa('chick_form.screen'));
        await waitFor(tester, byQa('nest_form.draft.notice'));
        await tapQa(tester, 'nest_form.draft.discard');
        await tapQa(tester, 'nest_form.draft.discard_confirm');
        await waitGone(tester, byQa('nest_form.draft.notice'));
        await tapQa(tester, 'shell.close');
        await waitFor(tester, byQa('nest_detail.screen'));
      },
    );

    late String nestKey;
    await qaStep(tester, 'P12.15', 'Filtres de la liste des nids', () async {
      await tapQa(tester, 'shell.nav.nests');
      await waitFor(tester, byQa('nests.filter.all'));
      for (final code in ['active', 'todo', 'done', 'all']) {
        await tapQa(tester, 'nests.filter.$code');
        await tester.pump(const Duration(milliseconds: 300));
        await expectTextIn(
          tester,
          'nests.filter.$code',
          matches(RegExp(r'\d')),
        );
        expect(byQa('nests.filter.all'), findsOneWidget);
      }
      await tapQa(tester, 'nests.filter.active');
      await waitFor(tester, byQa('nests.filtered_empty'));
      await tapQa(tester, 'nests.filtered_empty.reset');
      await tester.pump(const Duration(milliseconds: 300));
      expect(byQa('nests.filtered_empty'), findsNothing);
      await tapQa(tester, 'nests.filter.done');
      await tester.pump(const Duration(milliseconds: 300));
      final items = byQaPrefix('nests.item.');
      await waitFor(tester, items);
      nestKey =
          (items.first.evaluate().first.widget.key! as ValueKey<String>).value;
    });

    await qaStep(
      tester,
      'P12.16',
      'Photo de nid : ajouter puis supprimer',
      () async {
        await tapQa(tester, nestKey);
        await waitFor(tester, byQa('nest_detail.screen'));
        photoSource(tester).failNextWith = StateError('défaut simulé');
        await tapQa(tester, 'nest_detail.photo.add');
        await tapQa(tester, 'nest_detail.photo.source.gallery');
        await waitFor(tester, byQa('nest_detail.toast'));
        await expectTextIn(tester, 'nest_detail.toast', contains('Code : pick-StateError'));
        await tapQa(tester, 'nest_detail.photo.add');
        await tapQa(tester, 'nest_detail.photo.source.gallery');
        await revealQa(tester, 'nest_detail.photo.0');
        await expectPending(tester, 0, timeout: const Duration(seconds: 30));
        tick(tester);
        await tapQa(tester, 'nest_detail.photo.0.delete');
        await tapQa(tester, 'nest_detail.photo.confirm');
        await waitFor(tester, byQa('nest_detail.toast'));
        await expectTextIn(
          tester,
          'nest_detail.toast',
          contains('Photo mise à la corbeille'),
        );
        await waitGone(tester, byQa('nest_detail.photo.0'));
      },
    );

    await qaStep(
      tester,
      'P12.16b',
      'Photo de nid : annuler la suppression',
      () async {
        tick(tester);
        await tapQa(tester, 'nest_detail.undo');
        await revealQa(tester, 'nest_detail.photo.0');
      },
    );

    await qaStep(tester, 'P12.17', 'Visite : supprimer puis annuler', () async {
      await revealQa(tester, 'nest_detail.visit.0');
      await tapQa(tester, 'nest_detail.visit.delete.0');
      await tapQa(tester, 'nest_detail.item_delete.confirm');
      await waitGone(tester, byQa('nest_detail.visit.0'));
      await tapQa(tester, 'nest_detail.undo');
      await revealQa(tester, 'nest_detail.visit.0');
    });
    qaFinish();
  });
}
