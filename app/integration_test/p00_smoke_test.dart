import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P00 fumée', (tester) async {
    await launchApp(tester);
    await qaStep(
      tester,
      'P00.01',
      'Lancer l\'app : écran de connexion',
      () => waitFor(tester, byQa('auth.login.screen')),
    );
    await qaStep(
      tester,
      'P00.02',
      'Se connecter avec obs_alice',
      () => loginAs(tester, 'alice@example.test'),
    );
    await qaStep(tester, 'P00.03', 'La carte est visible', () async {
      await waitFor(tester, byQa('map.view'));
      expect(byQa('shell.nav.map'), findsOneWidget);
    });
    qaFinish();
  });
}
