import 'package:flutter_test/flutter_test.dart';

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

Future<void> transition(WidgetTester tester, String status) async {
  await tapQa(tester, 'nest_detail.transition.$status');
  tick(tester);
  await tapQa(tester, 'nest_detail.transition.confirm');
  await waitGone(tester, byQa('nest_detail.transition.confirm'));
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
    await loginAs(tester, 'alice@example.test');

    await qaStep(tester, 'P12.01', 'Onglet Nids puis « + Nid »', () async {
      await tapQa(tester, 'shell.nav.nests');
      await tapQa(tester, 'nests.new');
      await waitFor(tester, byQa('nest_form.screen'));
      await waitFor(tester, byQa('nest_form.location'));
      await expectTextIn(tester, 'nest_form.status', contains('Nid supposé'));
      await expectTextIn(tester, 'nest_form.species', contains('Busard indéterminé'));
      await expectTextIn(tester, 'nest_form.sheet_type', contains('NID'));
      await expectTextIn(tester, 'nest_form.nest_type', contains('Naissance'));
      await revealQa(tester, 'nest_form.protection_method');
      await expectTextIn(tester, 'nest_form.protection_method', contains('Pas d\'intervention'));
      await revealQa(tester, 'nest_form.farmer_agreement');
      await expectTextIn(tester, 'nest_form.farmer_agreement', contains('En attente'));
      await revealQa(tester, 'nest_form.location');
      await expectTextIn(tester, 'nest_form.location', contains('48.68000, 5.89000'));
    });

    await qaStep(tester, 'P12.02', 'Renseigner la fiche et enregistrer', () async {
      await chooseOption(tester, 'nest_form.species', 'nest_form.species.option.pygargus');
      await enterQa(tester, 'nest_form.commune_insee', '54528');
      await enterQa(tester, 'nest_form.lieu_dit', 'Le Grand Champ');
      await enterQa(tester, 'nest_form.local_code', 'A-01');
      await chooseOption(tester, 'nest_form.habitat', 'nest_form.habitat.option.BLE');
      await expectTextIn(tester, 'nest_form.habitat', contains('Blé (non barbu)'));
      await saveForm(tester);
      await expectTextIn(tester, 'nest_detail.status', contains('Nid supposé'));
      await expectTextIn(tester, 'nest_detail.next_action', contains('Passer au drone'));
      await expectTextIn(tester, 'nest_detail.national_code', contains('26CP54528A'));
    });

    await qaStep(tester, 'P12.03', 'Transitions possibles', () async {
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

    await qaStep(tester, 'P12.04', 'Nid localisé', () async {
      await transition(tester, 'located');
      await expectTextIn(tester, 'nest_detail.status', contains('Nid localisé'));
      await expectTextIn(tester, 'nest_detail.next_action', contains('Poser un jalon, prévenir l\'agriculteur'));
    });

    await qaStep(tester, 'P12.05', 'Drone, accord de l\'agriculteur, jalons', () async {
      await openEdit(tester);
      await setSwitch(tester, 'nest_form.drone_used', true);
      await enterQa(tester, 'nest_form.drone_flights', '2');
      await chooseOption(tester, 'nest_form.farmer_agreement', 'nest_form.farmer_agreement.option.yes');
      await pickDate(tester, 'nest_form.farmer_contacted_on', '14/06/2026');
      await enterQa(tester, 'nest_form.farmer_contact', 'Agriculteur Fictif');
      await setSwitch(tester, 'nest_form.stakes', true);
      await saveForm(tester);
      await expectTextIn(tester, 'nest_detail.farmer_contact', contains('Agriculteur Fictif'));
    });

    await qaStep(tester, 'P12.06', 'Transition Nid jalonné', () async {
      await transition(tester, 'marked');
      await expectTextIn(tester, 'nest_detail.status', contains('Nid jalonné'));
      await expectTextIn(tester, 'nest_detail.next_action', contains('Poser un enclos'));
    });

    await qaStep(tester, 'P12.07', 'Protection et déplacements', () async {
      await openEdit(tester);
      await chooseOption(tester, 'nest_form.protection_method', 'nest_form.protection_method.option.CAG');
      await pickDate(tester, 'nest_form.protection_installed_on', '15/06/2026');
      await tapQa(tester, 'nest_form.move.add');
      await enterQa(tester, 'nest_form.move.0', '15');
      await tapQa(tester, 'nest_form.move.add');
      await enterQa(tester, 'nest_form.move.1', '20');
      await expectTextIn(tester, 'nest_form.moves_total', contains('35 m'));
      await saveForm(tester);
    });

    await qaStep(tester, 'P12.08', 'Transition Protégé', () async {
      await transition(tester, 'protected');
      await expectTextIn(tester, 'nest_detail.status', contains('Protégé'));
      await expectTextIn(tester, 'nest_detail.next_action', contains('Contrôler régulièrement'));
    });

    await qaStep(tester, 'P12.09', 'Ajouter une visite', () async {
      await tapQa(tester, 'nest_detail.visit.add');
      await waitFor(tester, byQa('visit_form.screen'));
      await enterQa(tester, 'visit_form.eggs_seen', '4');
      await enterQa(tester, 'visit_form.chicks_seen', '0');
      await enterQa(tester, 'visit_form.notes', 'Couvaison en cours');
      tick(tester);
      await tapQa(tester, 'visit_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      await revealQa(tester, 'nest_detail.visit.0');
      await expectTextIn(tester, 'nest_detail.visit.0', allOf(contains('15/06/2026'), contains('œufs : 4')));
    });

    await qaStep(tester, 'P12.10', 'Ajouter un poussin', () async {
      await tapQa(tester, 'nest_detail.chick.add');
      await waitFor(tester, byQa('chick_form.screen'));
      await enterQa(tester, 'chick_form.ring_number', 'FRP-0100');
      await enterQa(tester, 'chick_form.weight_g', '250');
      await chooseOption(tester, 'chick_form.sex', 'chick_form.sex.option.female_probable');
      await enterQa(tester, 'chick_form.wing_mm', '98');
      await pickDate(tester, 'chick_form.ringed_on', '15/06/2026');
      await expectTextIn(tester, 'chick_form.age_preview', allOf(contains('14 jours'), contains('01/06/2026')));
      tick(tester);
      await tapQa(tester, 'chick_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      await revealQa(tester, 'nest_detail.chick.0');
      await expectTextIn(tester, 'nest_detail.chick.0', contains('FRP-0100'));
    });

    await qaStep(tester, 'P12.11', 'Envols et moisson', () async {
      await openEdit(tester);
      await enterQa(tester, 'nest_form.chicks_max', '3');
      await enterQa(tester, 'nest_form.fledged_before_harvest', '2');
      await enterQa(tester, 'nest_form.fledged_after_harvest', '1');
      await pickDate(tester, 'nest_form.fledging_on', '30/06/2026');
      await pickDate(tester, 'nest_form.harvest_on', '10/07/2026');
      await chooseOption(tester, 'nest_form.harvest_precision', 'nest_form.harvest_precision.option.before');
      await expectTextIn(tester, 'nest_form.fledged_total', contains('3'));
      await saveForm(tester);
    });

    await qaStep(tester, 'P12.12', 'Jeunes à l\'envol puis enclos retiré', () async {
      await transition(tester, 'fledged');
      await expectTextIn(tester, 'nest_detail.status', contains('Jeunes à l\'envol'));
      await transition(tester, 'fledged_cleared');
      await expectTextIn(tester, 'nest_detail.status', contains('Envol, enclos retiré'));
      await expectTextIn(tester, 'nest_detail.next_action', contains('Fiche prête à exporter'));
      await revealQa(tester, 'nest_detail.status');
      for (final status in _statuses) {
        expect(byQa('nest_detail.transition.$status'), findsNothing, reason: status);
      }
    });

    await qaStep(tester, 'P12.13', 'Historique', () async {
      await revealQa(tester, 'nest_detail.history');
      await tester.tap(find.text('Historique des statuts'));
      await tester.pump(const Duration(milliseconds: 400));
      await revealQa(tester, 'nest_detail.history.5');
      expect(byQa('nest_detail.history.6'), findsNothing);
      final dated = RegExp(r'\d{2}/\d{2}/\d{4}');
      for (var i = 0; i < 6; i++) {
        await expectTextIn(tester, 'nest_detail.history.$i', matches(dated));
      }
    });

    await qaStep(tester, 'P12.14', 'Valeur inhabituelle : 12 œufs', () async {
      await openEdit(tester);
      await enterQa(tester, 'nest_form.eggs_count', '12');
      await revealQa(tester, 'nest_form.warning');
      await expectTextIn(tester, 'nest_form.warning', contains('Valeur inhabituelle'));
      expect(await enabled(tester, 'nest_form.save'), isTrue);
    });
    qaFinish();
  });
}
