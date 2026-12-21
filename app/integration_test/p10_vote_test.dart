import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

int count(WidgetTester tester, String key) =>
    int.parse(RegExp(r'\((\d+)\)').firstMatch(textIn(tester, key))!.group(1)!);

double score(WidgetTester tester) => double.parse(
  RegExp(r'(\d+,\d+)').firstMatch(textIn(tester, 'obs_detail.score'))!.group(1)!.replaceAll(',', '.'),
);

bool active(WidgetTester tester, String key) =>
    find.descendant(of: byQa(key), matching: find.byType(FilledButton)).evaluate().isNotEmpty;

Future<void> waitCount(WidgetTester tester, String key, int expected) async {
  final deadline = DateTime.now().add(qaWait());
  while (count(tester, key) != expected) {
    if (DateTime.now().isAfter(deadline)) {
      fail('$key : ${textIn(tester, key)} au lieu de $expected');
    }
    await tester.pump(const Duration(milliseconds: 150));
  }
}

void main() {
  initBinding();

  testWidgets('P10 Voter sur une observation', (tester) async {
    final ids = loadIds();
    final target = ids['OBS_BRUNO_PUBLIC']!;
    const at = LatLng(48.699, 5.905);
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');
    late int up0;
    late int down0;
    late double score0;
    late double scoreUp;

    await qaStep(tester, 'P10.01', 'Alice vote « Fiable »', () async {
      await openObservationFromMap(tester, target, at);
      await waitFor(tester, byQa('obs_detail.vote_up'));
      up0 = count(tester, 'obs_detail.vote_up');
      down0 = count(tester, 'obs_detail.vote_down');
      score0 = score(tester);
      await tapQa(tester, 'obs_detail.vote_up');
      await waitCount(tester, 'obs_detail.vote_up', up0 + 1);
      expect(active(tester, 'obs_detail.vote_up'), isTrue);
      scoreUp = score(tester);
      expect(scoreUp, isNot(score0));
    });

    await qaStep(tester, 'P10.02', 'Alice vote « Douteuse »', () async {
      await tapQa(tester, 'obs_detail.vote_down');
      await waitCount(tester, 'obs_detail.vote_down', down0 + 1);
      expect(active(tester, 'obs_detail.vote_down'), isTrue);
      expect(active(tester, 'obs_detail.vote_up'), isFalse);
      expect(count(tester, 'obs_detail.vote_up'), up0);
      expect(score(tester), lessThan(scoreUp));
    });

    await qaStep(tester, 'P10.03', 'Réappuyer « Douteuse »', () async {
      await tapQa(tester, 'obs_detail.vote_down');
      await waitCount(tester, 'obs_detail.vote_down', down0);
      expect(active(tester, 'obs_detail.vote_down'), isFalse);
      expect(active(tester, 'obs_detail.vote_up'), isFalse);
    });

    await qaStep(tester, 'P10.04', 'Sa propre observation : pas de vote', () async {
      await tapQa(tester, 'shell.nav.mine');
      await tapQa(tester, 'mine.item.${ids['OBS_ALICE_2']}');
      await waitFor(tester, byQa('obs_detail.screen'));
      await expectAbsent(tester, 'obs_detail.vote_up');
    });

    await qaStep(tester, 'P10.05', 'obs_novice vote « Fiable »', () async {
      await logoutViaSettings(tester);
      await loginFromLoginScreen(tester, 'novice@example.test');
      await waitFor(tester, byQa('shell.nav.map'));
      await openObservationFromMap(tester, target, at);
      await tapQa(tester, 'obs_detail.vote_up');
      await waitFor(tester, byQa('vote.not_counted_hint'));
      await expectTextIn(tester, 'vote.not_counted_hint', contains('Votre vote sera compté après 7 jours et 3 observations'),
      );
      expect(count(tester, 'obs_detail.vote_up'), up0);
    });
    qaFinish();
  });
}
