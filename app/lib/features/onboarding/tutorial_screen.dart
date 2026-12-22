import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'onboarding_controller.dart';
import 'onboarding_keys.dart';
import 'tutorial_chapters.dart';
import 'tutorial_model.dart';

class TutorialScreen extends ConsumerWidget {
  const TutorialScreen({super.key});

  Future<void> _reset(BuildContext context, WidgetRef ref) async {
    final s = t.tutorial;
    final ok = await showSbConfirm(
      context: context,
      title: s.reset_title,
      message: s.reset_message,
      confirmLabel: s.reset_confirm,
      cancelLabel: t.common.cancel,
      confirmQaKey: OnboardingKeys.resetConfirm,
      cancelQaKey: OnboardingKeys.resetCancel,
    );
    if (!ok || !context.mounted) return;
    ref.read(onboardingProvider.notifier).resetTips();
    SbToast.show(context, message: s.reset_done);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final s = t.tutorial;
    final user = ref.watch(currentUserProvider);
    final data = ref.watch(onboardingProvider.select((st) => st.data));
    final chapters = user == null ? const <ChapterDef>[] : chaptersFor(user);
    final controller = ref.read(onboardingProvider.notifier);
    return SettingsPage(
      title: s.title,
      child: QaId(
        OnboardingKeys.screen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(s.intro, style: sb.text.body.copyWith(color: sb.isSun ? c.ink : c.inkMuted)),
            const SizedBox(height: 20),
            for (final chapter in chapters) ...[
              _ChapterCard(
                chapter: chapter,
                excluded: chapter.excludedFor(user!),
                progress: data.progress(chapter.id),
                fresh: chapter.since > data.version && data.welcome.contains(WelcomeKind.full),
                onPlay: () => controller.startChapter(chapter.id),
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 8),
            SbButton(
              qaKey: OnboardingKeys.replayAll,
              label: s.replay_all,
              leading: const Icon(Icons.replay_rounded),
              expanded: true,
              onPressed: chapters.isEmpty ? null : controller.replayAll,
            ),
            const SizedBox(height: 12),
            SbButton(
              qaKey: OnboardingKeys.reset,
              label: s.reset,
              kind: SbButtonKind.outline,
              leading: const Icon(Icons.restart_alt_rounded),
              expanded: true,
              onPressed: () => _reset(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChapterCard extends StatelessWidget {
  const _ChapterCard({
    required this.chapter,
    required this.excluded,
    required this.progress,
    required this.fresh,
    required this.onPlay,
  });

  final ChapterDef chapter;
  final Set<int> excluded;
  final ChapterProgress progress;
  final bool fresh;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final s = t.tutorial;
    final total = chapter.steps.length - excluded.length;
    final position = [for (var i = 0; i <= progress.step; i++) if (!excluded.contains(i)) i].length;
    final (label, tone, icon) = switch (progress.status) {
      ChapterStatus.done => (s.status.done, SbTone.success, Icons.check_circle_rounded),
      ChapterStatus.inProgress => (
        s.status.in_progress(step: '${position.clamp(1, total)}', total: '$total'),
        SbTone.accent,
        Icons.timelapse_rounded,
      ),
      ChapterStatus.notStarted => (s.status.not_started, SbTone.neutral, Icons.radio_button_unchecked_rounded),
    };
    final action = switch (progress.status) {
      ChapterStatus.done => s.replay,
      ChapterStatus.inProgress => s.resume,
      ChapterStatus.notStarted => s.start,
    };
    final stacked = sbTextScale(context) > 1.3 || MediaQuery.sizeOf(context).width < 380;
    final button = SbButton(
      qaKey: OnboardingKeys.chapterPlay(chapter.id),
      label: action,
      kind: progress.status == ChapterStatus.done ? SbButtonKind.outline : SbButtonKind.tonal,
      semanticLabel: '$action : ${chapter.title()}',
      expanded: stacked,
      onPressed: onPlay,
    );
    return SbCard(
      qaKey: OnboardingKeys.chapter(chapter.id),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: sb.isSun ? c.surface : c.primaryContainer,
                  borderRadius: BorderRadius.circular(SbRadius.s),
                  border: sb.isSun ? Border.all(color: c.lineStrong, width: 2) : null,
                ),
                child: Icon(chapter.icon, color: sb.isSun ? c.ink : c.onPrimaryContainer),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(header: true, child: Text(chapter.title(), style: sb.text.titleSmall)),
                    const SizedBox(height: 2),
                    Text(
                      chapter.summary(),
                      style: sb.text.bodySmall.copyWith(color: sb.isSun ? c.ink : c.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              QaId(
                OnboardingKeys.chapterState(chapter.id),
                child: SbStatusPill(label: label, tone: tone, icon: icon),
              ),
              if (fresh) SbStatusPill(label: s.status.kNew, tone: SbTone.info),
              Text(
                s.steps_count(count: '$total'),
                style: sb.text.caption.copyWith(color: sb.isSun ? c.ink : c.inkMuted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (stacked) button else Align(alignment: Alignment.centerRight, child: button),
        ],
      ),
    );
  }
}
