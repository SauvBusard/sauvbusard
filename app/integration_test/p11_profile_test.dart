import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

int endorsements(WidgetTester tester) =>
    int.parse(RegExp(r'\d+').firstMatch(textIn(tester, 'profile.endorse_count'))!.group(0)!);

Future<void> waitEndorsements(WidgetTester tester, int expected) async {
  final deadline = DateTime.now().add(qaWait());
  while (endorsements(tester) != expected) {
    if (DateTime.now().isAfter(deadline)) {
      fail('recommandations : ${textIn(tester, 'profile.endorse_count')} au lieu de $expected');
    }
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  initBinding();

  testWidgets('P11 Profil public et recommandation', (tester) async {
    final ids = loadIds();
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');
    late int initial;

    await qaStep(tester, 'P11.01', 'Ouvrir le profil de l\'auteur', () async {
      await openObservationFromMap(tester, ids['OBS_BRUNO_PUBLIC']!, const LatLng(48.699, 5.905));
      await tapQa(tester, 'obs_detail.author');
      await waitFor(tester, byQa('profile.screen'));
      await waitFor(tester, byQa('profile.reputation'));
      await expectTextIn(tester, 'profile.screen', contains('obs_bruno'));
      await expectTextIn(tester, 'profile.screen', contains('Membre depuis'));
      await expectTextIn(tester, 'profile.screen', contains('Observations'));
      await expectTextIn(tester, 'profile.reputation', matches(RegExp(r'\d')));
      await waitFor(tester, byQa('profile.level'));
      initial = endorsements(tester);
    });

    await qaStep(tester, 'P11.02', 'Recommander', () async {
      await tapQa(tester, 'profile.endorse');
      await waitEndorsements(tester, initial + 1);
      await expectTextIn(tester, 'profile.endorse', contains('Recommandé'));
    });

    await qaStep(tester, 'P11.03', 'Retirer la recommandation', () async {
      await tapQa(tester, 'profile.endorse');
      await waitEndorsements(tester, initial);
      await expectTextIn(tester, 'profile.endorse', contains('Je recommande cet observateur'));
    });

    await qaStep(tester, 'P11.04', 'Mon profil public', () async {
      await goBack(tester);
      await goBack(tester);
      await tapQa(tester, 'shell.nav.settings');
      await tapQa(tester, 'settings.public_profile');
      await waitFor(tester, byQa('profile.screen'));
      await expectTextIn(tester, 'profile.screen', contains('obs_alice'));
      await expectAbsent(tester, 'profile.endorse');
    });
    qaFinish();
  });
}
