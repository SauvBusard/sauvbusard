import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

Future<void> editCount(WidgetTester tester, String id, String count) async {
  await tapQa(tester, 'shell.nav.mine');
  await tapQa(tester, 'mine.item.$id');
  await waitFor(tester, byQa('obs_detail.screen'));
  await tapQa(tester, 'obs_detail.edit');
  await waitFor(tester, byQa('capture.screen'));
  await waitFor(tester, byQa('capture.location.summary'));
  await enterQa(tester, 'capture.count', count);
  await tapQa(tester, 'capture.save');
  await waitFor(tester, byQa('obs_detail.screen'));
}

Future<void> remoteCount(
  WidgetTester tester,
  QaApi api,
  String id,
  int count,
  DateTime updatedAt,
) async {
  final current = await observationOnServer(tester, api, id);
  current['count'] = count;
  current['updated_at'] = updatedAt.toUtc().toIso8601String();
  await api.put(tester, '/api/v1/observations/$id', current);
}

Future<void> waitServerCount(WidgetTester tester, QaApi api, String id, int count) async {
  final deadline = DateTime.now().add(const Duration(seconds: 20));
  while (true) {
    final server = await observationOnServer(tester, api, id);
    if (server['count'] == count) return;
    if (DateTime.now().isAfter(deadline)) fail('count serveur ${server['count']} au lieu de $count');
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  initBinding();

  testWidgets('P22 Conflit entre deux appareils', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'alice@example.test');
    final api = QaApi();
    await api.login(tester, 'alice@example.test');
    final base = DateTime.parse('2026-06-15T10:00:00+02:00');
    late String id;

    await qaStep(tester, 'P22.01', 'Créer une observation synchronisée', () async {
      id = await quickCapture(tester);
      await observationOnServer(tester, api, id);
      await expectTextIn(tester, 'shell.sync_badge', equals('0'), timeout: const Duration(seconds: 15));
    });

    await qaStep(tester, 'P22.02', 'Hors ligne : effectif 4 à 10:05', () async {
      await setOnline(tester, false);
      fixedClock(tester).set(base.add(const Duration(minutes: 5)));
      await editCount(tester, id, '4');
      await expectTextIn(tester, 'shell.sync_badge', equals('1'));
    });

    await qaStep(tester, 'P22.03', 'Appareil B : effectif 7 à 10:10', () async {
      await remoteCount(tester, api, id, 7, base.add(const Duration(minutes: 10)));
      final server = await observationOnServer(tester, api, id);
      expect(server['count'], 7);
    });

    await qaStep(tester, 'P22.04', 'Réseau rétabli : la version la plus récente gagne', () async {
      await setOnline(tester, true);
      await waitFor(tester, byQa('sync.conflict_notice'));
      await expectTextIn(tester, 'sync.conflict_notice', contains('Saisie modifiée sur un autre appareil : la version la plus récente est conservée'),
      );
      await waitServerCount(tester, api, id, 7);
      await tapQa(tester, 'shell.nav.mine');
      await tapQa(tester, 'mine.item.$id');
      await waitFor(tester, byQa('obs_detail.screen'));
      await tapQa(tester, 'obs_detail.edit');
      await waitFor(tester, byQa('capture.count'));
      expect(fieldValue(tester, 'capture.count'), '7');
      await goBack(tester);
      await goBack(tester);
    });

    await qaStep(tester, 'P22.05', 'Variante : modification locale à 10:15', () async {
      await setOnline(tester, false);
      fixedClock(tester).set(base.add(const Duration(minutes: 15)));
      await remoteCount(tester, api, id, 9, base.add(const Duration(minutes: 12)));
      await editCount(tester, id, '4');
      await setOnline(tester, true);
      await waitServerCount(tester, api, id, 4);
    });
    qaFinish();
  });
}
