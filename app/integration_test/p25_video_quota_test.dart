import 'package:flutter_test/flutter_test.dart';

import 'support/harness.dart';
import 'support/qa_step.dart';

void main() {
  initBinding();

  testWidgets('P25 Quota de vidéos', (tester) async {
    await launchApp(tester);
    await loginAs(tester, 'obs_alice');
    final api = QaApi();
    await api.login(tester, 'obs_alice');
    final ids = loadIds();
    final clip = clipBytes('harrier_clip.mp4');

    await qaStep(tester, 'P25.10', 'Quota de vidéos atteint', () async {
      final first = await api.uploadVideo(tester, observationId: ids['OBS_ALICE_5'], file: clip);
      expect(first.status, 200);
      final second = await api.createVideo(
        tester,
        id: uuid4(),
        observationId: ids['OBS_ALICE_6'],
        file: clip,
      );
      expect(second.status, 409);
      expect(second.code, 'video_quota_exceeded');
    });

    await qaBug(tester, 'P25.11', 'L\'app affiche le refus de quota', 'video-refusal-hidden', () async {
      final before = await localObservationIds(tester);
      await tapQa(tester, 'capture.fab');
      await waitFor(tester, byQa('capture.screen'));
      await revealQa(tester, 'capture.video.add');
      await tapQa(tester, 'capture.video.add');
      await tapQa(tester, 'capture.video.source.camera');
      await waitFor(tester, byQa('capture.video.thumb'));
      await tapQa(tester, 'capture.save');
      await waitFor(tester, byQa('capture.saved'));
      final id = await newObservationId(tester, before);
      await tapQa(tester, 'shell.nav.mine');
      await tapQa(tester, 'mine.item.$id');
      await waitFor(tester, byQa('obs_detail.sync_error'));
      await expectTextIn(tester, 'obs_detail.sync_error', contains('quota de vidéos atteint'));
    });
    qaFinish();
  });
}
