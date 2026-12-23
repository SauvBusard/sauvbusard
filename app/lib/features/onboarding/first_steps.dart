import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../feedback/feedback_entry.dart';
import '../map/map_providers.dart';
import '../stats/stats_repository.dart';
import 'onboarding_controller.dart';
import 'onboarding_keys.dart';
import 'tutorial_chapters.dart';
import 'tutorial_model.dart';

String firstStepLabel(FirstStepTask task) {
  final s = t.tutorial.first_steps.task;
  return switch (task) {
    FirstStepTask.practice => s.practice,
    FirstStepTask.observation => s.observation,
    FirstStepTask.sync => s.sync,
    FirstStepTask.legend => s.legend,
    FirstStepTask.rules => s.rules,
    FirstStepTask.twoFactor => s.two_factor,
  };
}

String firstStepHint(FirstStepTask task) {
  final s = t.tutorial.first_steps.hint;
  return switch (task) {
    FirstStepTask.practice => s.practice,
    FirstStepTask.observation => s.observation,
    FirstStepTask.sync => s.sync,
    FirstStepTask.legend => s.legend,
    FirstStepTask.rules => s.rules,
    FirstStepTask.twoFactor => s.two_factor,
  };
}

String _taskId(FirstStepTask task) => switch (task) {
  FirstStepTask.twoFactor => 'two_factor',
  _ => task.name,
};

bool membersOnlyNoticeShown(WidgetRef ref, String location) =>
    switch (location) {
      '/map' => ref.watch(
        remoteMapProvider.select(
          (v) => !v.hasValue && isMembershipDenial(v.error),
        ),
      ),
      '/stats' => ref.watch(
        statsBundleProvider.select((v) => isMembershipDenial(v.error)),
      ),
      _ => false,
    };

class FirstStepsBanner extends ConsumerWidget {
  const FirstStepsBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(onboardingPromptsProvider);
    final pending = ref.watch(
      currentUserProvider.select((u) => u?.isPending ?? true),
    );
    final state = ref.watch(onboardingProvider);
    if (!enabled ||
        pending ||
        !state.loaded ||
        !state.data.showChecklist ||
        membersOnlyNoticeShown(ref, '/map')) {
      return const SizedBox.shrink();
    }
    final sb = context.sb;
    final c = sb.colors;
    final f = t.tutorial.first_steps;
    final done = state.data.tasks.length;
    final total = FirstStepTask.values.length;
    final nextTask = FirstStepTask.values.firstWhere(
      (task) => !state.data.tasks.contains(task),
    );
    final progress = f.progress(done: '$done', total: '$total');
    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          bottom: BorderSide(
            color: sb.isSun ? c.lineStrong : c.line,
            width: sb.borderWidth,
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: QaId(
              OnboardingKeys.firstSteps,
              child: SbPressable(
                onTap: () => showFirstSteps(context, ref),
                radius: SbRadius.s,
                semanticLabel:
                    '${f.title}, $progress. ${f.next(task: firstStepLabel(nextTask))}. ${f.open}',
                excludeChildSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                  child: Row(
                    children: [
                      _ProgressRing(done: done, total: total),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${f.title} · $progress',
                              style: sb.text.label,
                            ),
                            Text(
                              f.next(task: firstStepLabel(nextTask)),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: sb.text.bodySmall.copyWith(
                                color: sb.isSun ? c.ink : c.inkMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: c.inkMuted),
                    ],
                  ),
                ),
              ),
            ),
          ),
          QaId(
            OnboardingKeys.firstStepsDismiss,
            child: SbPressable(
              onTap: () =>
                  ref.read(onboardingProvider.notifier).dismissChecklist(),
              radius: 24,
              semanticLabel: f.dismiss,
              excludeChildSemantics: true,
              child: SizedBox(
                width: sb.target,
                height: sb.target,
                child: Icon(Icons.close_rounded, color: c.inkMuted, size: 22),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return SizedBox(
      width: 40,
      height: 40,
      child: CustomPaint(
        painter: _RingPainter(
          value: total == 0 ? 0 : done / total,
          track: sb.isSun ? c.surfaceSunken : c.line,
          fill: sb.isSun ? c.ink : c.primary,
          width: sb.isSun ? 5 : 4,
        ),
        child: Center(
          child: Text(
            '$done',
            style: sb.text.label.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.value,
    required this.track,
    required this.fill,
    required this.width,
  });

  final double value;
  final Color track;
  final Color fill;
  final double width;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(width / 2);
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..color = track;
    canvas.drawArc(rect, 0, math.pi * 2, false, base);
    if (value <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      math.pi * 2 * value,
      false,
      base
        ..color = fill
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.value != value ||
      old.track != track ||
      old.fill != fill ||
      old.width != width;
}

Future<void> showFirstSteps(BuildContext context, WidgetRef ref) {
  final f = t.tutorial.first_steps;
  return showSbSheet<void>(
    context: context,
    title: f.title,
    builder: (sheet) =>
        const QaId(OnboardingKeys.firstStepsSheet, child: _FirstStepsList()),
  );
}

class _FirstStepsList extends ConsumerWidget {
  const _FirstStepsList();

  void _go(BuildContext context, WidgetRef ref, FirstStepTask task) {
    final router = GoRouter.of(context);
    final controller = ref.read(onboardingProvider.notifier);
    Navigator.of(context).pop();
    switch (task) {
      case FirstStepTask.practice:
        controller.startChapter(Chapters.capture, fromStart: true);
      case FirstStepTask.observation:
        router.push('/capture');
      case FirstStepTask.sync:
        ref.read(syncEngineProvider).syncNow();
      case FirstStepTask.legend:
        controller.startChapter(Chapters.map, fromStart: true);
      case FirstStepTask.rules:
        router.push('/rules');
      case FirstStepTask.twoFactor:
        router.push('/settings/security');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final f = t.tutorial.first_steps;
    final tasks = ref.watch(onboardingProvider.select((s) => s.data.tasks));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          f.sheet_hint,
          style: sb.text.bodySmall.copyWith(
            color: sb.isSun ? c.ink : c.inkMuted,
          ),
        ),
        const SizedBox(height: 12),
        for (final task in FirstStepTask.values)
          _TaskRow(
            task: task,
            done: tasks.contains(task),
            onGo: () => _go(context, ref, task),
          ),
      ],
    );
  }
}

class _TaskRow extends StatelessWidget {
  const _TaskRow({required this.task, required this.done, required this.onGo});

  final FirstStepTask task;
  final bool done;
  final VoidCallback onGo;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final f = t.tutorial.first_steps;
    final id = _taskId(task);
    final mark = done
        ? Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: sb.isSun ? c.ink : c.primary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.check_rounded,
              size: 20,
              color: sb.isSun ? c.surface : c.onPrimary,
            ),
          )
        : Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: c.lineStrong, width: 2),
            ),
          );
    return QaId(
      OnboardingKeys.firstStepsTask(id),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Semantics(
              label: done ? f.done_label : f.todo_label,
              child: ExcludeSemantics(child: mark),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    firstStepLabel(task),
                    style: sb.text.label.copyWith(
                      color: done ? c.inkMuted : c.ink,
                      decoration: done ? TextDecoration.lineThrough : null,
                      decorationColor: c.inkMuted,
                    ),
                  ),
                  Text(
                    firstStepHint(task),
                    style: sb.text.bodySmall.copyWith(
                      color: sb.isSun ? c.ink : c.inkMuted,
                    ),
                  ),
                ],
              ),
            ),
            if (!done) ...[
              const SizedBox(width: 8),
              SbButton(
                qaKey: OnboardingKeys.firstStepsGo(id),
                label: f.go,
                kind: SbButtonKind.tonal,
                semanticLabel: '${f.go} : ${firstStepLabel(task)}',
                onPressed: onGo,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class TutorialHelpButton extends ConsumerWidget {
  const TutorialHelpButton({super.key, required this.location});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final pending = ref.watch(
      currentUserProvider.select((u) => u?.isPending ?? false),
    );
    if (membersOnlyNoticeShown(ref, location)) return const SizedBox.shrink();
    return QaId(
      OnboardingKeys.help,
      child: SbPressable(
        onTap: () {
          final chapter = chapterForLocation(location, pending: pending);
          if (chapter == null) {
            context.push('/settings/tutorial');
          } else {
            ref
                .read(onboardingProvider.notifier)
                .startChapter(chapter, fromStart: true);
          }
        },
        onLongPress: () => openFeedbackOrExplain(context, ref),
        radius: 24,
        semanticLabel: t.tutorial.help,
        excludeChildSemantics: true,
        child: SizedBox(
          width: sb.target,
          height: sb.target,
          child: Icon(Icons.help_outline_rounded, color: sb.colors.ink),
        ),
      ),
    );
  }
}
