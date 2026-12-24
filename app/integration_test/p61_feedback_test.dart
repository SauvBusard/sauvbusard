import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

final _coordinate = RegExp(r'\d{1,3}\.\d{4,}');

void main() {
  initBinding();

  testWidgets('P61 Signaler un problème — app', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final run = uniqueRun();

    await qaStep(tester, 'P61.01', 'Appui long sur l\'aide de la carte : formulaire et notice avant de quitter l\'app', () async {
      await waitFor(tester, byQa('shell.help'));
      await tester.longPress(byQa('shell.help'));
      await waitFor(tester, byQa('feedback.screen'));
      await expectTextIn(tester, 'feedback.public_notice', contains('Il sera public'));
      await expectTextIn(tester, 'feedback.public_notice', contains('position de nid'));
      await expectTextIn(tester, 'feedback.public_notice', contains('localiser un nid'));
      expect(isActive(tester, 'feedback.category.bug'), isTrue);
    });

    await qaStep(tester, 'P61.02', 'Sans description rien ne s\'ouvre', () async {
      await tapQa(tester, 'feedback.open_github');
      await waitFor(tester, byQa('feedback.error'));
      expect(externalNavigator(tester).opened, isEmpty);
    });

    await qaStep(tester, 'P61.03', 'Bug : GitHub s\'ouvre avec un ticket prérempli sans donnée personnelle', () async {
      await enterQa(tester, 'feedback.description', 'La carte reste blanche $run près de 48.69214, 6.18432 au nid 26CP10175A, vu par obs_alice');
      await enterQa(tester, 'feedback.steps', 'Ouvrir la carte puis zoomer');
      await tapQa(tester, 'feedback.open_github');
      final uri = externalNavigator(tester).last!;
      expect(uri.host, 'github.com');
      expect(uri.path, '/SauvBusard/sauvbusard/issues/new');
      expect(uri.queryParameters['labels'], 'feedback,bug,app');
      expect(uri.queryParameters['title'], startsWith('[app] Bug : La carte reste blanche'));
      final body = uri.queryParameters['body']!;
      expect(body, contains(run));
      expect(body, contains('- Écran : /map'));
      expect(body, contains('- Type : bug'));
      expect(body, contains('- Version : '));
      expect(body, contains('- Plateforme : '));
      expect(uri.toString().length, lessThanOrEqualTo(6000));
      for (final text in [uri.toString(), body]) {
        expect(text, isNot(contains('obs_alice')));
        expect(text, isNot(contains('26CP10175A')));
        expect(_coordinate.hasMatch(text), isFalse);
      }
    });

    await qaStep(tester, 'P61.04', 'Réglages › Aide › « Signaler un problème ou donner un avis » : idée', () async {
      await goBack(tester);
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.feedback');
      await waitFor(tester, byQa('feedback.screen'));
      await tapQa(tester, 'feedback.category.idea');
      await enterQa(tester, 'feedback.description', 'Idée $run');
      await tapQa(tester, 'feedback.open_github');
      final uri = externalNavigator(tester).last!;
      expect(uri.queryParameters['labels'], 'feedback,enhancement,app');
      expect(uri.queryParameters['title'], startsWith('[app] Idée ou amélioration : Idée'));
      expect(uri.queryParameters['body'], contains('- Type : idea'));
    });
    qaFinish();
  });
}
