import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/ui.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P04 Valeurs par défaut et derniers choix', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final api = QaApi();
    await api.login(tester, 'obs_alice');

    await qaStep(
      tester,
      'P04.01',
      'Nouvelle saisie sans rien toucher',
      () async {
        await tapQa(tester, 'capture.fab');
        await waitFor(tester, byQa('capture.screen'));
        await expectTextIn(
          tester,
          'capture.species',
          contains('Busard indéterminé'),
        );
        await expectTextIn(tester, 'capture.sex', contains('Indéterminé'));
        await expectTextIn(tester, 'capture.behaviour', contains('1'));
        await expectTextIn(
          tester,
          'capture.tag_status',
          contains('Pas vérifié'),
        );
        await revealQa(tester, 'capture.melanistic');
        expect(fieldValue(tester, 'capture.count'), '1');
        expect(switchValue(tester, 'capture.melanistic'), isFalse);
        await expectAbsent(tester, 'capture.repeat_last');
      },
    );

    await qaStep(
      tester,
      'P04.01b',
      'Valeurs par défaut en contour, un appui les confirme',
      () async {
        Finder badge(String option, Key key) =>
            find.descendant(of: byQa(option), matching: find.byKey(key));
        const sexOption = 'capture.sex.option.unknown';
        const speciesOption = 'capture.species.option.unknown';
        await expectTextIn(tester, 'capture.species', contains('(par défaut)'));
        await expectTextIn(tester, 'capture.sex', contains('(par défaut)'));
        await expectTextIn(
          tester,
          'capture.tag_status',
          contains('(par défaut)'),
        );
        expect(badge(speciesOption, sbDefaultBadgeKey), findsOneWidget);
        expect(badge(speciesOption, sbSelectedBadgeKey), findsNothing);
        expect(badge(sexOption, sbDefaultBadgeKey), findsOneWidget);
        await tapQa(tester, speciesOption);
        await tester.pump(const Duration(milliseconds: 200));
        expect(badge(speciesOption, sbSelectedBadgeKey), findsOneWidget);
        expect(badge(speciesOption, sbDefaultBadgeKey), findsNothing);
        await expectTextIn(
          tester,
          'capture.species',
          isNot(contains('(par défaut)')),
        );
        expect(badge(sexOption, sbDefaultBadgeKey), findsOneWidget);
      },
    );

    await qaStep(tester, 'P04.02', 'Enregistrer', () async {
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
    });

    await qaStep(
      tester,
      'P04.02b',
      'Le message d\'enregistrement disparaît seul',
      () async {
        await waitGone(
          tester,
          byQa('capture.saved'),
          timeout: const Duration(seconds: 6),
        );
      },
    );

    await qaStep(
      tester,
      'P04.03',
      'Marquage Lu, saisie X1, puis Non',
      () async {
        await waitToastGone(tester);
        final before = await localObservationIds(tester);
        await tapQa(tester, 'capture.fab');
        await waitFor(tester, byQa('capture.screen'));
        await chooseOption(tester, 'capture.tag_status', 'read');
        await enterQa(tester, 'capture.wing_tag_code', 'X1');
        expect(fieldValue(tester, 'capture.wing_tag_code'), 'X1');
        await chooseOption(tester, 'capture.tag_status', 'no');
        await tester.pump(const Duration(milliseconds: 200));
        expect(byQa('capture.wing_tag_code'), findsNothing);
        expect(byQa('capture.ring_number'), findsNothing);
        await tapQa(tester, 'capture.save');
        await waitFor(tester, byQa('capture.saved'));
        final id = await newObservationId(tester, before);
        final server = await observationOnServer(tester, api, id);
        expect(server['wing_tag_code'], isNull);
        await waitToastGone(tester);
      },
    );

    await qaStep(
      tester,
      'P04.04',
      'Dernier choix d\'espèce mémorisé',
      () async {
        await tapQa(tester, 'capture.fab');
        await waitFor(tester, byQa('capture.screen'));
        await chooseOption(tester, 'capture.species', 'cyaneus');
        await tapQa(tester, 'capture.save');
        await waitFor(tester, byQa('capture.saved'));
        await waitToastGone(tester);
        await tapQa(tester, 'capture.fab');
        await waitFor(tester, byQa('capture.screen'));
        await expectTextIn(
          tester,
          'capture.species',
          contains('Busard Saint-Martin'),
        );
        await tapQa(tester, 'capture.close');
        await waitFor(tester, byQa('shell.nav.map'));
      },
    );

    await qaStep(tester, 'P04.05', 'Comme la dernière fois', () async {
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await chooseOption(tester, 'capture.sex', 'female');
      await chooseOption(tester, 'capture.behaviour', '3', viaSheet: true);
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      await waitToastGone(tester);
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await expectTextIn(tester, 'capture.sex', contains('Indéterminé'));
      await tapQa(tester, 'capture.repeat_last');
      await expectTextIn(tester, 'capture.sex', contains('Femelle'));
      await expectTextIn(tester, 'capture.behaviour', contains('3'));
      await tapQa(tester, 'capture.close');
      await waitFor(tester, byQa('shell.nav.map'));
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.draft.notice'));
      await tapQa(tester, 'capture.draft.discard');
      await tapQa(tester, 'capture.draft.discard_confirm');
      await waitGone(tester, byQa('capture.draft.notice'));
      await expectTextIn(tester, 'capture.sex', contains('Indéterminé'));
      await tapQa(tester, 'capture.close');
      await waitFor(tester, byQa('shell.nav.map'));
    });

    await qaStep(
      tester,
      'P04.06',
      'Appui long sur le bouton central',
      () async {
        await tester.longPress(byQa('capture.fab'));
        await waitFor(tester, byQa('capture.screen'));
        await expectTextIn(tester, 'capture.sex', contains('Femelle'));
        await expectTextIn(tester, 'capture.behaviour', contains('3'));
        await tapQa(tester, 'capture.close');
        await waitFor(tester, byQa('shell.nav.map'));
      },
    );

    await qaStep(
      tester,
      'P04.07',
      'Désactiver « Mémoriser mes derniers choix »',
      () async {
        await tapQa(tester, 'shell.nav.settings');
        await waitFor(tester, byQa('settings.remember_last'));
        await setSwitch(tester, 'settings.remember_last', false);
        expect(switchValue(tester, 'settings.remember_last'), isFalse);
        await tapQa(tester, 'shell.nav.map');
        await tapQa(tester, 'capture.fab');
        await waitFor(tester, byQa('capture.screen'));
        await expectTextIn(
          tester,
          'capture.species',
          contains('Busard indéterminé'),
        );
        await expectAbsent(tester, 'capture.draft.notice');
      },
    );
    qaFinish();
  });
}
