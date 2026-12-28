import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> transition(WidgetTester tester, String status, {String? note}) async {
  await tapQa(tester, 'nest_detail.transition.$status');
  if (note != null) {
    await enterQa(tester, 'nest_detail.transition.note', note);
  }
  tick(tester);
  await tapQa(tester, 'nest_detail.transition.confirm');
  await waitGone(tester, byQa('nest_detail.transition.confirm'));
}

Set<String> nestItemKeys() => {
  for (final e in byQaPrefix('nests.item.').evaluate()) (e.widget.key as ValueKey<String>).value,
};

void main() {
  initBinding();

  testWidgets('P13 Nid en échec', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    late Set<String> before;

    await qaStep(tester, 'P13.01', 'Nouveau nid, localisé, protégé (clôture électrique)', () async {
      await tapQa(tester, 'shell.nav.nests');
      await waitFor(tester, byQa('nests.new'));
      if (byQa('nests.filter.all').evaluate().isNotEmpty) await tapQa(tester, 'nests.filter.all');
      await settle(tester);
      before = nestItemKeys();
      await tapQa(tester, 'nests.new');
      await waitFor(tester, byQa('nest_form.location'));
      tick(tester);
      await tapQa(tester, 'nest_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      await transition(tester, 'located');
      await tapQa(tester, 'nest_detail.edit');
      await waitFor(tester, byQa('nest_form.screen'));
      await chooseOption(tester, 'nest_form.protection_method', 'CEL', viaSheet: true);
      tick(tester);
      await tapQa(tester, 'nest_form.save');
      await waitFor(tester, byQa('nest_detail.screen'));
      await transition(tester, 'protected');
      await expectTextIn(tester, 'nest_detail.status', contains('Protégé'));
    });

    await qaStep(tester, 'P13.02', 'Protégé en échec : cause Prédation', () async {
      await transition(tester, 'failed_protected', note: 'Prédation');
      await expectTextIn(tester, 'nest_detail.status', contains('Protégé en échec'));
      await expectTextIn(tester, 'nest_detail.next_action', contains('Retirer l\'enclos'));
    });

    await qaStep(tester, 'P13.03', 'Nid en échec', () async {
      await transition(tester, 'failed');
      await expectTextIn(tester, 'nest_detail.toast', contains('Statut passé à « Nid en échec »'));
      expect(byQa('nest_detail.undo'), findsOneWidget);
      await expectTextIn(tester, 'nest_detail.status', contains('Nid en échec'));
      expect(find.textContaining('Fiche close après l\'échec'), findsOneWidget);
      expect(find.textContaining('complète'), findsNothing);
      expect(find.textContaining('Prédation'), findsWidgets);
    });

    await qaStep(tester, 'P13.04', 'Supprimer et confirmer', () async {
      await tapQa(tester, 'nest_detail.delete');
      await tapQa(tester, 'nest_detail.delete.confirm');
      await waitFor(tester, byQa('nests.new'));
      await expectTextIn(tester, 'nest_detail.toast', contains('Nid mis à la corbeille'));
      if (byQa('nests.filter.all').evaluate().isNotEmpty) await tapQa(tester, 'nests.filter.all');
      await settle(tester);
      expect(nestItemKeys(), before);
    });

    await qaStep(tester, 'P13.05', 'Annuler la suppression', () async {
      await tapToastAction(tester, 'nest_detail.undo');
      await waitFor(tester, byQa('nests.filter.all'));
      await tapQa(tester, 'nests.filter.all');
      await settle(tester);
      expect(nestItemKeys().length, before.length + 1);
    });
    qaFinish();
  });
}
