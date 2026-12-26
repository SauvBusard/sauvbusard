import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/routes.dart';
import '../../core/auth/session.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'changelog.dart';
import 'onboarding_controller.dart';
import 'tour_overlay.dart';
import 'tutorial_chapters.dart';
import 'tutorial_model.dart';
import 'welcome_panel.dart';
import 'whats_new_sheet.dart';

class OnboardingHost extends ConsumerStatefulWidget {
  const OnboardingHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<OnboardingHost> createState() => _OnboardingHostState();
}

class _OnboardingHostState extends ConsumerState<OnboardingHost> {
  late final GoRouter _router = ref.read(routerProvider);
  ChildBackButtonDispatcher? _back;

  OnboardingController get _controller => ref.read(onboardingProvider.notifier);

  @override
  void initState() {
    super.initState();
    _router.routerDelegate.addListener(_onRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onRoute());
  }

  @override
  void dispose() {
    _router.routerDelegate.removeListener(_onRoute);
    _syncBack(false);
    super.dispose();
  }

  String? get _location {
    try {
      return _router.state.uri.path;
    } on Object {
      return null;
    }
  }

  void _onRoute() {
    if (!mounted) return;
    final location = _location;
    if (location != null) _controller.onLocation(location);
  }

  void _syncBack(bool active) {
    final root = _router.backButtonDispatcher;
    if (active && _back == null) {
      _back = root.createChildBackButtonDispatcher()
        ..addCallback(_onBack)
        ..takePriority();
    } else if (!active && _back != null) {
      final back = _back!;
      _back = null;
      back.removeCallback(_onBack);
      root.forget(back);
    }
  }

  Future<bool> _onBack() async {
    final state = ref.read(onboardingProvider);
    if (state.welcome != null) {
      _controller.closeWelcome();
    } else if (state.run != null) {
      _controller.stop();
    }
    return true;
  }

  void _onState(OnboardingState? previous, OnboardingState next) {
    _syncBack(next.run != null || next.welcome != null);
    final before = previous?.run;
    final run = next.run;
    if (run != null && (before == null || before.chapter != run.chapter)) {
      final user = ref.read(currentUserProvider);
      final path = user == null ? null : run.def.pathFor(user);
      if (path != null && _location != path) _router.go(path);
    }
    if (before != null && run == null) {
      if (before.chapter == Chapters.capture && _location == '/capture' && _router.canPop()) {
        _router.pop();
      }
      final context = rootNavigatorKey.currentContext;
      if (context != null) {
        final done = before.news.isNotEmpty
            ? before.isLast
            : next.data.progress(before.chapter).status == ChapterStatus.done;
        if (done) HapticFeedback.mediumImpact();
        SemanticsService.sendAnnouncement(
          View.of(context),
          done
              ? t.tutorial.overlay.done(chapter: before.def.title())
              : t.tutorial.overlay.stopped,
          Directionality.of(context),
        );
      }
    }
    final news = next.news;
    if (news != null && previous?.news == null) _showNews(news);
    final offer = next.offer;
    if (offer != null && previous?.offer != offer) {
      final context = rootNavigatorKey.currentContext;
      final def = chapterById(offer);
      if (context != null && def != null) {
        SbToast.show(
          context,
          message: t.tutorial.new_chapter(title: def.title()),
          actionLabel: t.tutorial.new_chapter_open,
          onAction: () => _controller.startChapter(offer),
        );
      }
      _controller.clearOffer();
    }
  }

  Future<void> _showNews(List<ChangelogEntry> entries) async {
    final context = rootNavigatorKey.currentState?.overlay?.context;
    final user = ref.read(currentUserProvider);
    if (context == null || user == null) {
      _controller.closeNews();
      return;
    }
    final versions = {for (final e in entries) e.version};
    final discover = await showWhatsNew(
      context,
      entries: entries,
      canDiscover: newsChapters(user, versions).isNotEmpty,
    );
    if (mounted) _controller.closeNews(discover: discover);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(onboardingProvider, _onState);
    final state = ref.watch(onboardingProvider);
    final user = ref.watch(currentUserProvider);
    final welcome = state.welcome;
    final run = state.run;
    return Stack(
      children: [
        widget.child,
        if (welcome != null && user != null)
          Positioned.fill(
            child: WelcomePanel(
              kind: welcome,
              name: user.pseudonym,
              onStart: () => _controller.closeWelcome(start: true),
              onLater: _controller.closeWelcome,
            ),
          ),
        if (run != null)
          Positioned.fill(
            child: TourOverlay(
              key: ValueKey(run.chapter),
              run: run,
              root: () => context as Element,
              onNext: _controller.next,
              onPrevious: _controller.previous,
              onSkip: _controller.stop,
              onMissing: _controller.skipMissing,
            ),
          ),
      ],
    );
  }
}
