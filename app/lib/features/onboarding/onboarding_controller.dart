import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/session.dart';
import '../../core/db/daos.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import 'changelog.dart';
import 'tutorial_chapters.dart';
import 'tutorial_model.dart';

final onboardingPromptsProvider = Provider<bool>((ref) => true);

const practicePref = 'tutorial.practice';

String tutorialPrefKey(String userId) => 'tutorial.$userId';

@immutable
class TourRun {
  const TourRun({
    required this.chapter,
    required this.step,
    this.queue = const [],
    this.skipped = const {},
    this.excluded = const {},
    this.news = const {},
  });

  final String chapter;
  final int step;
  final List<String> queue;
  final Set<int> skipped;
  final Set<int> excluded;
  final Set<String> news;

  ChapterDef get def => chapterById(chapter)!;
  TourStep get current => def.steps[step];
  int get total => def.steps.length;
  int get shown => total - excluded.length;
  int get position => [for (var i = 0; i <= step; i++) if (!excluded.contains(i)) i].length;
  bool get isLast => position >= shown;

  bool get canGoBack {
    if (step == 0) return false;
    final previous = def.steps[step - 1];
    return previous.group == current.group &&
        previous.action != StepAction.tap &&
        !skipped.contains(step - 1) &&
        !excluded.contains(step - 1);
  }

  int nextApplicable(int from) {
    var i = from;
    while (i < total && excluded.contains(i)) {
      i++;
    }
    return i;
  }

  TourRun at(int value, {Set<int>? skipped}) => TourRun(
    chapter: chapter,
    step: value,
    queue: queue,
    skipped: skipped ?? this.skipped,
    excluded: excluded,
    news: news,
  );
}

@immutable
class OnboardingState {
  const OnboardingState({
    this.userId,
    this.data = const TutorialData(),
    this.loaded = false,
    this.welcome,
    this.run,
    this.offer,
    this.news,
  });

  final String? userId;
  final TutorialData data;
  final bool loaded;
  final WelcomeKind? welcome;
  final TourRun? run;
  final String? offer;
  final List<ChangelogEntry>? news;

  bool get practice => run?.chapter == Chapters.capture;

  OnboardingState copyWith({
    TutorialData? data,
    bool? loaded,
    Object? welcome = _keep,
    Object? run = _keep,
    Object? offer = _keep,
    Object? news = _keep,
  }) => OnboardingState(
    userId: userId,
    data: data ?? this.data,
    loaded: loaded ?? this.loaded,
    welcome: identical(welcome, _keep) ? this.welcome : welcome as WelcomeKind?,
    run: identical(run, _keep) ? this.run : run as TourRun?,
    offer: identical(offer, _keep) ? this.offer : offer as String?,
    news: identical(news, _keep) ? this.news : news as List<ChangelogEntry>?,
  );

  static const _keep = Object();
}

final _liveObservationsProvider = StreamProvider<List<Observation>>(
  (ref) => ref.watch(observationsDaoProvider).watchLive(),
);

final _pendingObservationIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(outboxDaoProvider).watchPendingIds(OutboxEntity.observation),
);

final firstStepSignalsProvider = Provider<({bool observed, bool synced})?>((ref) {
  final me = ref.watch(currentUserProvider.select((u) => u?.id));
  final live = ref.watch(_liveObservationsProvider).value;
  final pending = ref.watch(_pendingObservationIdsProvider).value;
  if (me == null || live == null || pending == null) return null;
  final own = [
    for (final o in live)
      if (o.authorId == me) o,
  ];
  return (
    observed: own.isNotEmpty,
    synced: own.any((o) => !pending.contains(o.id)),
  );
});

class OnboardingController extends Notifier<OnboardingState> {
  Future<void> _writes = Future<void>.value();
  String? _location;

  @override
  OnboardingState build() {
    final userId = ref.watch(currentUserProvider.select((u) => u?.id));
    if (userId == null) return const OnboardingState();
    ref.listen(firstStepSignalsProvider, (_, _) => _syncSignals());
    ref.listen(
      currentUserProvider.select((u) => u?.totpEnabled ?? false),
      (_, _) => _syncSignals(),
    );
    Future<void>.microtask(() => _load(userId));
    return OnboardingState(userId: userId);
  }

  Future<void> _load(String userId) async {
    final db = ref.read(appDatabaseProvider);
    await purgePracticeLeftovers(db);
    final raw = await db.kvDao.pref(tutorialPrefKey(userId));
    if (!ref.mounted || state.userId != userId) return;
    state = state.copyWith(data: TutorialData.decode(raw), loaded: true);
    _syncSignals();
    final location = _location;
    if (location != null) onLocation(location);
  }

  void _commit(TutorialData data) {
    if (data == state.data) return;
    state = state.copyWith(data: data);
    final userId = state.userId;
    if (userId == null) return;
    final kv = ref.read(kvDaoProvider);
    final encoded = data.encode();
    _writes = _writes.then((_) => kv.setPref(tutorialPrefKey(userId), encoded));
  }

  Future<void> flush() => _writes;

  void _syncSignals() {
    if (!state.loaded) return;
    var data = state.data;
    final signals = ref.read(firstStepSignalsProvider);
    if (signals != null) {
      if (signals.observed) data = data.ticked(FirstStepTask.observation);
      if (signals.synced) data = data.ticked(FirstStepTask.sync);
    }
    if (ref.read(currentUserProvider)?.totpEnabled ?? false) {
      data = data.ticked(FirstStepTask.twoFactor);
    }
    _commit(data);
  }

  void onLocation(String location) {
    _location = location;
    final user = ref.read(currentUserProvider);
    if (user == null || !state.loaded) return;
    if (location == '/rules') markTask(FirstStepTask.rules);
    if (!ref.read(onboardingPromptsProvider)) return;
    if (state.run != null || state.welcome != null) return;
    final home = user.isPending ? '/pending' : '/map';
    if (location != home) return;
    final kind = user.isPending ? WelcomeKind.pending : WelcomeKind.full;
    if (!state.data.welcome.contains(kind)) {
      state = state.copyWith(welcome: kind);
      return;
    }
    if (kind == WelcomeKind.full && state.data.version < tutorialVersion) {
      final fresh = chaptersNewSince(state.data.version, chapterVersions());
      final offer = [
        for (final c in chaptersFor(user))
          if (fresh.contains(c.id)) c.id,
      ];
      _commit(state.data.acknowledged());
      if (offer.isNotEmpty) state = state.copyWith(offer: offer.first);
    }
    if (kind == WelcomeKind.full && state.offer == null) _checkNews();
  }

  void _checkNews() {
    final current = ref.read(appVersionProvider);
    if (parseVersion(current) == null || state.news != null) return;
    final entries = changelogSince(state.data.newsSeen, current);
    if (entries.isNotEmpty) {
      state = state.copyWith(news: entries);
    } else if (state.data.newsSeen != current) {
      _commit(state.data.newsAcknowledged(current));
    }
  }

  void closeNews({bool discover = false}) {
    final entries = state.news;
    if (entries == null) return;
    _commit(state.data.newsAcknowledged(ref.read(appVersionProvider)));
    state = state.copyWith(news: null);
    if (discover) startNews({for (final e in entries) e.version});
  }

  void startNews(Set<String> versions) {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final ids = newsChapters(user, versions);
    if (ids.isEmpty) return;
    startChapter(ids.first, queue: ids.sublist(1), news: versions);
  }

  void clearOffer() => state = state.copyWith(offer: null);

  void closeWelcome({bool start = false}) {
    final kind = state.welcome;
    if (kind == null) return;
    var data = state.data.welcomed(kind);
    final current = ref.read(appVersionProvider);
    if (kind == WelcomeKind.full && parseVersion(current) != null) {
      data = data.newsAcknowledged(current);
    }
    _commit(data);
    state = state.copyWith(welcome: null);
    if (start) startChapter(Chapters.capture);
  }

  void startChapter(
    String id, {
    bool fromStart = false,
    List<String> queue = const [],
    Set<String> news = const {},
  }) {
    final def = chapterById(id);
    final user = ref.read(currentUserProvider);
    if (def == null || user == null || !def.available(user)) return;
    final progress = state.data.progress(id);
    final tour = news.isNotEmpty;
    final restart = tour || fromStart || progress.status != ChapterStatus.inProgress;
    final excluded = tour ? def.excludedForNews(user, news) : def.excludedFor(user);
    final draft = TourRun(chapter: id, step: 0, queue: queue, excluded: excluded, news: news);
    final step = draft.nextApplicable(restart ? 0 : resumeStep(progress, def.checkpoints));
    if (step >= def.steps.length) return;
    if (!tour) _commit(restart ? state.data.restarted(id) : state.data.reached(id, step));
    state = state.copyWith(welcome: null, offer: null, run: draft.at(step));
  }

  void replayAll() {
    final user = ref.read(currentUserProvider);
    if (user == null) return;
    final ids = [for (final c in chaptersFor(user)) c.id];
    if (ids.isEmpty) return;
    startChapter(ids.first, fromStart: true, queue: ids.sublist(1));
  }

  void _goTo(int target, {Set<int>? skipped}) {
    final run = state.run;
    if (run == null) return;
    final step = target > run.step ? run.nextApplicable(target) : target;
    if (step >= run.total) {
      _finish();
      return;
    }
    if (run.news.isEmpty) _commit(state.data.reached(run.chapter, step));
    state = state.copyWith(run: run.at(step, skipped: skipped));
  }

  void next() {
    final run = state.run;
    if (run != null) _goTo(run.step + 1);
  }

  void previous() {
    final run = state.run;
    if (run != null && run.canGoBack) _goTo(run.step - 1);
  }

  void skipMissing() {
    final run = state.run;
    if (run == null) return;
    final group = run.current.group;
    var i = run.step + 1;
    if (group != null) {
      while (i < run.total && run.def.steps[i].group == group) {
        i++;
      }
    }
    _goTo(i, skipped: {...run.skipped, for (var j = run.step; j < i; j++) j});
  }

  void stop() {
    if (state.run == null) return;
    state = state.copyWith(run: null);
    unawaited(_clearPractice());
  }

  void _finish() {
    final run = state.run;
    if (run == null) return;
    if (run.news.isEmpty) {
      var data = state.data.completed(run.chapter);
      if (run.chapter == Chapters.capture) data = data.ticked(FirstStepTask.practice);
      _commit(data);
    }
    state = state.copyWith(run: null);
    unawaited(_clearPractice());
    if (run.queue.isNotEmpty) {
      startChapter(
        run.queue.first,
        fromStart: true,
        queue: run.queue.sublist(1),
        news: run.news,
      );
    }
  }

  void markTask(FirstStepTask task) {
    if (!state.loaded) return;
    _commit(state.data.ticked(task));
  }

  void dismissChecklist() => _commit(state.data.dismissChecklist());

  void resetTips() {
    _commit(state.data.resetTips());
    state = state.copyWith(run: null, welcome: null, offer: null, news: null);
  }

  Future<void> notePracticeDraft(String id) async {
    if (!state.practice) return;
    await ref.read(kvDaoProvider).setPref(practicePref, id);
  }

  Future<void> _clearPractice() async {
    await purgePracticeLeftovers(ref.read(appDatabaseProvider));
  }
}

final onboardingProvider = NotifierProvider<OnboardingController, OnboardingState>(
  OnboardingController.new,
);

final practiceCaptureProvider = Provider<bool>(
  (ref) => ref.watch(onboardingProvider.select((s) => s.practice)),
);

Future<bool> purgePracticeLeftovers(AppDatabase db) async {
  final id = await db.kvDao.pref(practicePref);
  if (id == null) return false;
  final files = <String>[];
  await db.transaction(() async {
    final videos = await (db.select(db.videosLocal)
          ..where((v) => v.observationId.equals(id)))
        .get();
    files.addAll([
      for (final v in videos)
        if (v.path != null) v.path!,
    ]);
    await (db.delete(db.outbox)
          ..where((o) => o.entity.equals(OutboxEntity.observation.wire) & o.entityId.equals(id)))
        .go();
    await (db.delete(db.photosLocal)..where((p) => p.observationId.equals(id))).go();
    await (db.delete(db.videosLocal)..where((v) => v.observationId.equals(id))).go();
    await (db.delete(db.observations)..where((o) => o.id.equals(id))).go();
    await db.kvDao.removePref(practicePref);
  });
  for (final path in files) {
    try {
      await File(path).delete();
    } on FileSystemException {
      continue;
    }
  }
  return true;
}
