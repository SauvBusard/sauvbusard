import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/features/admin/admin_keys.dart';
import 'package:sauvbusard/features/onboarding/onboarding_keys.dart';
import 'package:sauvbusard/features/onboarding/spotlight.dart';
import 'package:sauvbusard/features/onboarding/tutorial_chapters.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';

void main() {
  test('the admin chapter points at the Admin tab then its two lists', () {
    final admin = chapterById(Chapters.admin)!;
    expect(admin.startPath, '/map');
    expect(admin.steps.first.targets, [OnboardingKeys.navAdmin]);
    expect([for (final s in admin.steps.skip(1)) s.targets.single], [
      AdminKeys.homeValidations,
      AdminKeys.homeReports,
    ]);
  });

  group('TutorialData', () {
    test('round-trips through JSON', () {
      final data = const TutorialData()
          .welcomed(WelcomeKind.full)
          .reached('map', 3)
          .completed('capture')
          .ticked(FirstStepTask.legend)
          .dismissChecklist();
      expect(TutorialData.decode(data.encode()), data);
    });

    test('decoding garbage or unknown values falls back safely', () {
      expect(TutorialData.decode(null), const TutorialData());
      expect(TutorialData.decode('not json'), const TutorialData());
      expect(TutorialData.decode('[1,2]'), const TutorialData());
      final odd = TutorialData.decode(
        '{"version":"x","welcome":["full","nope"],"tasks":["sync","zzz"],'
        '"chapters":{"map":{"status":"inProgress","step":-4},"x":{"status":"bad"}}}',
      );
      expect(odd.version, 0);
      expect(odd.welcome, {WelcomeKind.full});
      expect(odd.tasks, {FirstStepTask.sync});
      expect(odd.progress('map'), const ChapterProgress(ChapterStatus.inProgress));
      expect(odd.chapters.containsKey('x'), isFalse);
    });

    test('a finished chapter is not downgraded by a later step', () {
      final data = const TutorialData().completed('map').reached('map', 2);
      expect(data.progress('map').status, ChapterStatus.done);
      expect(data.restarted('map').progress('map'), const ChapterProgress(ChapterStatus.inProgress));
    });

    test('the full welcome acknowledges the current version, the pending one does not', () {
      expect(const TutorialData().welcomed(WelcomeKind.pending).version, 0);
      expect(const TutorialData().welcomed(WelcomeKind.full).version, tutorialVersion);
    });

    test('resetting tips keeps real progress (tasks) and the version', () {
      final data = const TutorialData()
          .welcomed(WelcomeKind.full)
          .completed('capture')
          .ticked(FirstStepTask.observation)
          .dismissChecklist()
          .resetTips();
      expect(data.welcome, isEmpty);
      expect(data.chapters, isEmpty);
      expect(data.checklistDismissed, isFalse);
      expect(data.tasks, {FirstStepTask.observation});
      expect(data.version, tutorialVersion);
    });

    test('the checklist hides when dismissed or complete', () {
      expect(const TutorialData().showChecklist, isTrue);
      expect(const TutorialData().dismissChecklist().showChecklist, isFalse);
      var all = const TutorialData();
      for (final task in FirstStepTask.values) {
        all = all.ticked(task);
      }
      expect(all.checklistComplete, isTrue);
      expect(all.showChecklist, isFalse);
    });
  });

  group('resume and versions', () {
    test('resume goes back to the last checkpoint at or before the saved step', () {
      const checkpoints = [true, false, false, true, false];
      expect(resumeStep(const ChapterProgress(ChapterStatus.inProgress, 2), checkpoints), 0);
      expect(resumeStep(const ChapterProgress(ChapterStatus.inProgress, 4), checkpoints), 3);
      expect(resumeStep(const ChapterProgress(ChapterStatus.inProgress, 3), checkpoints), 3);
      expect(resumeStep(const ChapterProgress(ChapterStatus.inProgress, 99), checkpoints), 3);
      expect(resumeStep(const ChapterProgress(ChapterStatus.done, 4), checkpoints), 0);
    });

    test('the capture chapter always resumes from its first step', () {
      final capture = chapterById(Chapters.capture)!;
      for (var i = 0; i < capture.steps.length; i++) {
        expect(resumeStep(ChapterProgress(ChapterStatus.inProgress, i), capture.checkpoints), 0);
      }
    });

    test('only chapters newer than the stored version are re-offered', () {
      expect(chaptersNewSince(1, {'a': 1, 'b': 2, 'c': 3}), ['b', 'c']);
      expect(chaptersNewSince(3, {'a': 1, 'b': 2, 'c': 3}), isEmpty);
      expect(chaptersNewSince(0, chapterVersions()), [for (final c in tutorialChapters) c.id]);
    });

    test('every step stays short: at most two sentences', () {
      for (final chapter in tutorialChapters) {
        for (final step in chapter.steps) {
          final sentences = RegExp(r'[.!?](\s|$)').allMatches(step.body()).length;
          expect(sentences, lessThanOrEqualTo(2), reason: '${chapter.id}.${step.id}');
        }
      }
    });
  });

  group('card placement', () {
    const screen = Size(360, 640);
    const safe = EdgeInsets.only(top: 24, bottom: 16);
    const card = Size(336, 200);

    test('card sits at the bottom when the target is high', () {
      final pos = placeCard(screen: screen, safe: safe, hole: const Rect.fromLTWH(20, 80, 100, 48), card: card);
      expect(pos.dy + card.height, closeTo(640 - 16 - 12, 0.01));
    });

    test('card goes to the top when the target is at the bottom', () {
      const hole = Rect.fromLTWH(140, 560, 80, 64);
      final pos = placeCard(screen: screen, safe: safe, hole: hole, card: card);
      expect(pos.dy, closeTo(24 + 12, 0.01));
      expect((pos & card).overlaps(hole), isFalse);
    });

    test('a mid-screen target is never covered when one side has room', () {
      const hole = Rect.fromLTWH(20, 250, 320, 120);
      final pos = placeCard(screen: screen, safe: safe, hole: hole, card: const Size(336, 180));
      expect((pos & const Size(336, 180)).overlaps(hole), isFalse);
    });

    test('max height leaves the largest free side', () {
      const hole = Rect.fromLTWH(20, 100, 320, 60);
      expect(cardMaxHeight(screen: screen, safe: safe, hole: hole), closeTo(640 - 16 - 160 - 24, 0.01));
    });
  });
}
