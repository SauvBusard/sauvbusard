import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/features/onboarding/changelog.dart';
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> _waitStep(WidgetTester tester, String id) async {
  final deadline = DateTime.now().add(qaWait());
  while (readProvider(tester, onboardingProvider).run?.current.id != id) {
    if (DateTime.now().isAfter(deadline)) {
      throw TestFailure('Étape $id jamais atteinte (${readProvider(tester, onboardingProvider).run?.current.id})');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  final shown = find.ancestor(of: byQa('tutorial.card'), matching: find.byType(AnimatedOpacity));
  await waitFor(
    tester,
    find.byWidgetPredicate((w) => w is AnimatedOpacity && w.opacity == 1 && shown.evaluate().any((e) => e.widget == w)),
  );
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  initBinding();

  testWidgets('P57 Tutoriel : bienvenue, visite guidée, entraînement, premiers pas', (tester) async {
    final pseudonym = 'qa_tuto_${uniqueRun()}';
    await launchApp(tester, tutorial: true, overrides: [appVersionProvider.overrideWithValue('0.2.7')]);
    final api = await createAccount(tester, pseudonym);

    await qaStep(tester, 'P57.01', 'Premier lancement : bienvenue', () async {
      await loginFromLoginScreen(tester, pseudonym);
      await waitFor(tester, byQa('tutorial.welcome'));
      expect(find.textContaining(pseudonym), findsWidgets);
      expect(byQa('tutorial.welcome.later'), findsOneWidget);
    });

    await qaStep(tester, 'P57.02', 'Visite « Saisir une observation » : bouton Observer', () async {
      await tapQa(tester, 'tutorial.welcome.start');
      await waitGone(tester, byQa('tutorial.welcome'));
      await _waitStep(tester, 'fab');
      await expectTextIn(tester, 'tutorial.counter', contains('1 / 9'));
      await tapQa(tester, 'capture.fab');
      await _waitStep(tester, 'practice');
      await waitFor(tester, byQa('capture.practice_banner'));
      expect(find.text('Saisie d\'exercice'), findsWidgets);
    });

    await qaStep(tester, 'P57.03', 'Saisie d\'exercice jusqu\'à l\'enregistrement', () async {
      for (final id in ['position', 'species', 'sex', 'behaviour', 'media', 'save']) {
        await tapQa(tester, 'tutorial.next');
        await _waitStep(tester, id);
      }
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('tutorial.practice_done'));
      await _waitStep(tester, 'after');
      await waitFor(tester, byQa('shell.nav.map'));
      await tapQa(tester, 'tutorial.next');
      await waitGone(tester, byQa('tutorial.overlay'));
    });

    await qaStep(tester, 'P57.04', 'Rien n\'est envoyé ni enregistré', () async {
      expect(await localObservationIds(tester), isEmpty);
      expect(pendingCount(tester), 0);
      final mine = await api.get(tester, '/api/v1/observations?mine=true') as Map<String, dynamic>;
      expect(mine['items'] as List, isEmpty);
    });

    await qaStep(tester, 'P57.05', 'Premiers pas : cochés par de vraies actions', () async {
      await waitFor(tester, byQa('first_steps.card'));
      await expectTextIn(tester, 'first_steps.card', contains('1 sur 6'));
      await quickCapture(tester);
      await expectPending(tester, 0, timeout: const Duration(seconds: 15));
      await expectTextIn(tester, 'first_steps.card', contains('3 sur 6'));
      await tapQa(tester, 'first_steps.card');
      await waitFor(tester, byQa('first_steps.sheet'));
      expect(byQa('first_steps.task.observation'), findsOneWidget);
      expect(byQa('first_steps.task.observation.go'), findsNothing);
      expect(byQa('first_steps.task.sync.go'), findsNothing);
      expect(byQa('first_steps.task.legend.go'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await waitGone(tester, byQa('first_steps.sheet'));
    });

    await qaStep(tester, 'P57.06', 'Rejouer un chapitre depuis les réglages', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.tutorial');
      await waitFor(tester, byQa('tutorial.screen'));
      await expectTextIn(tester, 'tutorial.chapter.capture.state', contains('Terminé'));
      await expectTextIn(tester, 'tutorial.chapter.map.state', contains('Pas commencé'));
      await tapQa(tester, 'tutorial.chapter.map.play');
      await _waitStep(tester, 'layers_quick');
      await waitFor(tester, byQa('shell.nav.map'));
      await tapQa(tester, 'tutorial.skip');
      await waitGone(tester, byQa('tutorial.overlay'));
    });

    await qaStep(tester, 'P57.06b', 'Glossaire depuis les réglages', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.glossary');
      await waitFor(tester, byQa('glossary.screen'));
      await enterQa(tester, 'glossary.search', 'taquet');
      await waitFor(tester, byQa('glossary.entry.nest_type.hack'));
      await expectTextIn(tester, 'glossary.entry.nest_type.hack', allOf(contains('Élevage au taquet'), contains('Taquet')));
      expect(byQa('glossary.entry.sheet_type.CPL'), findsNothing);
      await enterQa(tester, 'glossary.search', 'zzzzqq');
      await waitFor(tester, byQa('glossary.empty'));
      await goBack(tester);
      await goBack(tester);
    });

    await qaStep(tester, 'P57.06c', 'Réglages › Aide › Nouveautés : feuille puis visite des nouveautés', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.whats_new');
      await waitFor(tester, byQa('whats_new.sheet'));
      expect(find.text('Nouveautés de la version 0.2.7'), findsWidgets);
      expect(byQa('whats_new.close'), findsOneWidget);
      await tapQa(tester, 'whats_new.discover');
      await waitGone(tester, byQa('whats_new.sheet'));
      await _waitStep(tester, 'layers_quick');
      await expectTextIn(tester, 'tutorial.counter', contains('1 / 4'));
      await tapQa(tester, 'tutorial.skip');
      await waitGone(tester, byQa('tutorial.overlay'));
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.whats_new');
      await waitFor(tester, byQa('whats_new.sheet'));
      await tapQa(tester, 'whats_new.close');
      await waitGone(tester, byQa('whats_new.sheet'));
      await goBack(tester);
    });

    await qaStep(tester, 'P57.07', 'Réinitialiser les astuces : la bienvenue revient', () async {
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.tutorial');
      await tapQa(tester, 'tutorial.reset');
      await tapQa(tester, 'tutorial.reset.confirm');
      await expectTextIn(tester, 'tutorial.chapter.capture.state', contains('Pas commencé'));
      await goBack(tester);
      await goBack(tester);
      await waitFor(tester, byQa('tutorial.welcome'));
      await tapQa(tester, 'tutorial.welcome.later');
      await waitGone(tester, byQa('tutorial.welcome'));
      await logoutViaSettings(tester);
    });
    qaFinish();
  });
}
