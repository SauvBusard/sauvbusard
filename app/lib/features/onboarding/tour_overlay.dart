import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/scheduler.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'onboarding_controller.dart';
import 'onboarding_keys.dart';
import 'spotlight.dart';
import 'tutorial_chapters.dart';

const tourTargetTimeout = Duration(milliseconds: 2500);

class TourOverlay extends StatefulWidget {
  const TourOverlay({
    super.key,
    required this.run,
    required this.root,
    required this.onNext,
    required this.onPrevious,
    required this.onSkip,
    required this.onMissing,
  });

  final TourRun run;
  final Element Function() root;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onSkip;
  final VoidCallback onMissing;

  @override
  State<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<TourOverlay> with TickerProviderStateMixin {
  final _overlayKey = GlobalKey();
  late final AnimationController _move = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    value: 1,
  );
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );
  SpotTarget? _from;
  SpotTarget? _to;
  List<Element> _elements = const [];
  bool _ready = false;
  Timer? _timer;
  int _token = 0;
  bool _advancing = false;
  Offset? _down;
  bool _ticking = false;
  double? _floor;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(TourOverlay old) {
    super.didUpdateWidget(old);
    if (old.run.chapter != widget.run.chapter || old.run.step != widget.run.step) {
      _resolve();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _move.dispose();
    _pulse.dispose();
    super.dispose();
  }

  bool get _reduceMotion => MediaQuery.disableAnimationsOf(context);

  RenderBox? get _box => _overlayKey.currentContext?.findRenderObject() as RenderBox?;

  void _resolve() {
    _timer?.cancel();
    final token = ++_token;
    _advancing = false;
    _elements = const [];
    if (_ready) setState(() => _ready = false);
    final deadline = tourTargetTimeout.inMilliseconds ~/ 100;
    var attempts = 0;
    var busy = false;
    Future<void> attempt() async {
      if (!mounted || token != _token || busy) return;
      final found = findTargets(widget.root(), widget.run.current.targets);
      if (found.isEmpty) {
        if (++attempts > deadline) {
          _timer?.cancel();
          debugPrint(
            'tutorial: ${widget.run.chapter}.${widget.run.current.id} skipped, '
            'target ${widget.run.current.targets.join('|')} missing',
          );
          widget.onMissing();
        }
        return;
      }
      busy = true;
      _timer?.cancel();
      await _reveal(found);
      if (!mounted || token != _token) return;
      _show(found);
    }

    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => attempt());
    SchedulerBinding.instance.addPostFrameCallback((_) => attempt());
  }

  Future<void> _reveal(List<Element> found) async {
    final duration = _reduceMotion ? Duration.zero : const Duration(milliseconds: 300);
    final element = found.first;
    if (!element.mounted) return;
    for (final policy in [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      if (!element.mounted) return;
      await Scrollable.ensureVisible(
        element,
        duration: duration,
        curve: Curves.easeOutCubic,
        alignmentPolicy: policy,
      );
    }
    await SchedulerBinding.instance.endOfFrame;
  }

  void _show(List<Element> found) {
    final box = _box;
    if (box == null) return;
    final target = measureTargets(found, box);
    if (target == null) return;
    final previous = _to == null ? null : _currentTarget();
    setState(() {
      _floor = bottomChromeTop(widget.root(), box);
      _elements = found;
      _from = previous;
      _to = target;
      _ready = true;
    });
    if (_reduceMotion || previous == null) {
      _move.value = 1;
    } else {
      _move.forward(from: 0);
    }
    if (!_reduceMotion) unawaited(_pulseTwice());
    _announce(target);
    _startTicking();
  }

  Future<void> _pulseTwice() async {
    final token = _token;
    for (var i = 0; i < 2; i++) {
      if (!mounted || token != _token) return;
      await _pulse.forward(from: 0).orCancel.catchError((Object _) {});
    }
    if (mounted) _pulse.value = 0;
  }

  SpotTarget? _currentTarget() {
    final a = _from;
    final b = _to;
    if (b == null) return null;
    if (a == null) return b;
    return SpotTarget.lerp(a, b, Curves.easeOutCubic.transform(_move.value));
  }

  void _startTicking() {
    if (_ticking) return;
    _ticking = true;
    SchedulerBinding.instance.addPostFrameCallback(_tick);
  }

  void _tick(Duration _) {
    if (!mounted) {
      _ticking = false;
      return;
    }
    final box = _box;
    if (_ready && box != null && _elements.isNotEmpty && !_advancing) {
      if (_elements.any((e) => !e.mounted)) {
        _ticking = false;
        _resolve();
        return;
      }
      final floor = bottomChromeTop(widget.root(), box);
      if (floor != _floor) setState(() => _floor = floor);
      final measured = measureTargets(_elements, box);
      final to = _to;
      if (measured != null && to != null && !measured.roughlyEquals(to)) {
        setState(() {
          _from = null;
          _to = measured;
        });
        _move.value = 1;
      }
    }
    SchedulerBinding.instance.addPostFrameCallback(_tick);
  }

  void _announce(SpotTarget target) {
    final run = widget.run;
    final step = run.current;
    final parts = [
      t.tutorial.overlay.label(
        chapter: run.def.title(),
        step: '${run.position}',
        total: '${run.shown}',
      ),
      step.title(),
      step.body(),
      if (target.label != null) t.tutorial.overlay.target(label: target.label!),
    ];
    SemanticsService.sendAnnouncement(
      View.of(context),
      parts.join('. '),
      Directionality.of(context),
    );
  }

  void _perform() {
    final step = widget.run.current;
    if (step.action == StepAction.tap) {
      final tap = _tapOf(_elements);
      HapticFeedback.selectionClick();
      tap?.call();
    } else {
      HapticFeedback.selectionClick();
    }
    widget.onNext();
  }

  VoidCallback? _tapOf(List<Element> elements) {
    VoidCallback? found;
    void visit(Element e) {
      if (found != null) return;
      final w = e.widget;
      if (w is SbPressable && w.onTap != null) {
        found = w.onTap;
        return;
      }
      if (w is GestureDetector && w.onTap != null) {
        found = w.onTap;
        return;
      }
      e.visitChildElements(visit);
    }

    for (final e in elements) {
      if (e.mounted) visit(e);
    }
    return found;
  }

  void _onHoleUp(PointerUpEvent event) {
    final down = _down;
    _down = null;
    if (down == null || (event.position - down).distance > kTouchSlop) return;
    final token = _token;
    _advancing = true;
    HapticFeedback.selectionClick();
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if (mounted && token == _token) widget.onNext();
    });
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final media = MediaQuery.of(context);
    final colors = SpotColors.of(sb);
    final step = widget.run.current;
    final target = _ready ? _to : null;
    final pass = step.action != StepAction.none && target != null;
    final hole = target?.rect;
    return QaId(
      OnboardingKeys.overlay,
      child: Stack(
        key: _overlayKey,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: SpotlightPainter(
                    move: _move,
                    pulse: _pulse,
                    from: _from,
                    to: _to,
                    colors: colors,
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: ExcludeSemantics(
              child: HoleBarrier(hole: target?.rrect, passThrough: pass),
            ),
          ),
          if (pass)
            Positioned.fromRect(
              rect: hole!,
              child: Listener(
                behavior: HitTestBehavior.translucent,
                onPointerDown: (e) => _down = e.position,
                onPointerUp: _onHoleUp,
                onPointerCancel: (_) => _down = null,
              ),
            ),
          Positioned.fill(
            child: CustomSingleChildLayout(
              delegate: _CardLayout(
                hole: hole,
                floor: _floor,
                safe: media.padding,
                margin: sb.margin,
              ),
              child: AnimatedOpacity(
                opacity: _ready ? 1 : 0,
                duration: sbDuration(context, 160),
                child: IgnorePointer(
                  ignoring: !_ready,
                  child: CoachCard(
                    run: widget.run,
                    targetLabel: target?.label,
                    onNext: _perform,
                    onPrevious: widget.onPrevious,
                    onSkip: widget.onSkip,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CardLayout extends SingleChildLayoutDelegate {
  _CardLayout({required this.hole, required this.floor, required this.safe, required this.margin});

  final Rect? hole;
  final double? floor;
  final EdgeInsets safe;
  final double margin;

  EdgeInsets _insets(Size size) {
    final floor = this.floor;
    if (floor == null) return safe;
    return safe.copyWith(bottom: math.max(safe.bottom, size.height - floor));
  }

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final size = constraints.biggest;
    final safe = _insets(size);
    final width = (size.width - safe.horizontal - 2 * margin).clamp(0.0, 460.0);
    return BoxConstraints(
      minWidth: width,
      maxWidth: width,
      maxHeight: cardMaxHeight(screen: size, safe: safe, hole: hole),
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) =>
      placeCard(screen: size, safe: _insets(size), hole: hole, card: childSize);

  @override
  bool shouldRelayout(_CardLayout old) =>
      old.hole != hole || old.floor != floor || old.safe != safe || old.margin != margin;
}

class CoachCard extends StatelessWidget {
  const CoachCard({
    super.key,
    required this.run,
    required this.onNext,
    required this.onPrevious,
    required this.onSkip,
    this.targetLabel,
  });

  final TourRun run;
  final String? targetLabel;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final o = t.tutorial.overlay;
    final step = run.current;
    final scale = sbTextScale(context);
    final hint = switch (step.action) {
      StepAction.tap => o.tap_hint,
      StepAction.tapOptional => o.tap_optional_hint,
      StepAction.none => null,
    };
    final counter = o.counter(step: '${run.position}', total: '${run.shown}');
    final header = Row(
      children: [
        Expanded(
          child: Text(
            run.def.title(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: sb.text.labelSmall.copyWith(color: c.inkMuted),
          ),
        ),
        const SizedBox(width: 8),
        QaId(
          OnboardingKeys.counter,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: sb.isSun ? c.selected : c.primaryContainer,
              borderRadius: BorderRadius.circular(SbRadius.full),
              border: sb.isSun ? Border.all(color: c.lineStrong, width: 2) : null,
            ),
            child: Text(
              counter,
              style: sb.text.labelSmall.copyWith(
                color: sb.isSun ? c.onSelected : c.onPrimaryContainer,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
      ],
    );
    final progress = ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < run.shown; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: i < run.position ? (sb.isSun ? c.ink : c.primary) : (sb.isSun ? c.surfaceSunken : c.line),
                  borderRadius: BorderRadius.circular(2),
                  border: sb.isSun && i >= run.position ? Border.all(color: c.lineStrong) : null,
                ),
              ),
            ),
          ],
        ],
      ),
    );
    final next = SbButton(
      qaKey: OnboardingKeys.next,
      label: run.isLast && run.queue.isEmpty ? o.finish : o.next,
      leading: Icon(run.isLast && run.queue.isEmpty ? Icons.check_rounded : Icons.arrow_forward_rounded),
      expanded: true,
      onPressed: onNext,
    );
    final previous = run.canGoBack
        ? SbButton(
            qaKey: OnboardingKeys.previous,
            label: o.previous,
            kind: SbButtonKind.outline,
            onPressed: onPrevious,
          )
        : null;
    final skip = SbButton(
      qaKey: OnboardingKeys.skip,
      label: o.skip,
      kind: SbButtonKind.text,
      onPressed: onSkip,
    );
    final stacked = scale > 1.3 || sb.isSun || MediaQuery.sizeOf(context).width < 380;
    final actions = stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              next,
              const SizedBox(height: 8),
              Row(
                children: [
                  if (previous != null) Expanded(child: previous) else const Spacer(),
                  const SizedBox(width: 8),
                  Expanded(child: skip),
                ],
              ),
            ],
          )
        : Row(
            children: [
              skip,
              const Spacer(),
              if (previous != null) ...[previous, const SizedBox(width: 8)],
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 140),
                child: IntrinsicWidth(child: next),
              ),
            ],
          );
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 10),
        progress,
        const SizedBox(height: 14),
        Semantics(
          header: true,
          child: QaId(OnboardingKeys.title, child: Text(step.title(), style: sb.text.titleSmall)),
        ),
        const SizedBox(height: 6),
        Text(step.body(), style: sb.text.body),
        if (hint != null) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.touch_app_outlined, size: 20, color: sb.isSun ? c.ink : c.primary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(hint, style: sb.text.bodySmall.copyWith(color: c.inkMuted)),
              ),
            ],
          ),
        ],
        if (targetLabel != null)
          Semantics(
            label: t.tutorial.overlay.target(label: targetLabel!),
            child: const SizedBox.shrink(),
          ),
      ],
    );
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: content,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: actions,
        ),
      ],
    );
    return Semantics(
      container: true,
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: t.tutorial.overlay.label(
        chapter: run.def.title(),
        step: '${run.position}',
        total: '${run.shown}',
      ),
      child: QaId(
        OnboardingKeys.card,
        child: Material(
          type: MaterialType.transparency,
          child: Container(
            decoration: BoxDecoration(
              color: c.surfaceRaised,
              borderRadius: BorderRadius.circular(SbRadius.l),
              border: Border.all(
                color: sb.isSun ? c.lineStrong : c.line,
                width: sb.isSun ? 2 : 1,
              ),
              boxShadow: sb.isSun
                  ? null
                  : const [BoxShadow(color: Color(0x40000000), offset: Offset(0, 8), blurRadius: 24)],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SbRadius.l - 1),
              child: body,
            ),
          ),
        ),
      ),
    );
  }
}
