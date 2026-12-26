import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart';
import 'package:sauvbusard/features/onboarding/tutorial_chapters.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';

import '../../support/test_app.dart';
import 'onboarding_support.dart' show pendingUser;

class _Session extends SessionController {
  _Session(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;

  void set(SessionState value) => state = value;
}

const _otherUser = Me(
  id: '018f0000-0000-7000-8000-0000000000cc',
  pseudonym: 'obs_bruno',
  displayName: null,
  role: 'observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

void main() {
  late AppDatabase db;
  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  ProviderContainer make({Me user = testUser, bool prompts = true}) {
    final container = ProviderContainer(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sessionProvider.overrideWith(() => _Session(SessionSignedIn(user))),
        syncAutoStartProvider.overrideWithValue(false),
        onboardingPromptsProvider.overrideWithValue(prompts),
      ],
    );
    addTearDown(container.dispose);
    container.listen(onboardingProvider, (_, _) {});
    return container;
  }

  Future<void> loaded(ProviderContainer c) async {
    for (var i = 0; i < 50 && !c.read(onboardingProvider).loaded; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.read(onboardingProvider).loaded, isTrue);
  }

  test('welcome is offered once, only on the home screen', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.onLocation('/capture');
    expect(c.read(onboardingProvider).welcome, isNull);
    ctrl.onLocation('/map');
    expect(c.read(onboardingProvider).welcome, WelcomeKind.full);
    ctrl.closeWelcome();
    ctrl.onLocation('/mine');
    ctrl.onLocation('/map');
    expect(c.read(onboardingProvider).welcome, isNull);
    await ctrl.flush();
    final again = make();
    await loaded(again);
    again.read(onboardingProvider.notifier).onLocation('/map');
    expect(again.read(onboardingProvider).welcome, isNull);
  });

  test('a pending account gets the reduced welcome on its waiting screen', () async {
    final c = make(user: pendingUser);
    await loaded(c);
    c.read(onboardingProvider.notifier).onLocation('/map');
    expect(c.read(onboardingProvider).welcome, isNull);
    c.read(onboardingProvider.notifier).onLocation('/pending');
    expect(c.read(onboardingProvider).welcome, WelcomeKind.pending);
  });

  test('prompts disabled: no welcome, replay still possible', () async {
    final c = make(prompts: false);
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.onLocation('/map');
    expect(c.read(onboardingProvider).welcome, isNull);
    ctrl.startChapter(Chapters.map);
    expect(c.read(onboardingProvider).run?.chapter, Chapters.map);
  });

  test('state is per account and survives a restart', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.startChapter(Chapters.map);
    ctrl.next();
    ctrl.next();
    ctrl.next();
    ctrl.stop();
    await ctrl.flush();
    expect(c.read(onboardingProvider).data.progress(Chapters.map), const ChapterProgress(ChapterStatus.inProgress, 3));

    final other = make(user: _otherUser);
    await loaded(other);
    expect(other.read(onboardingProvider).data.progress(Chapters.map), ChapterProgress.none);

    final restarted = make();
    await loaded(restarted);
    restarted.read(onboardingProvider.notifier).startChapter(Chapters.map);
    expect(restarted.read(onboardingProvider).run?.step, 1);
  });

  test('an account switch keeps each account its own progress through the data wipes', () async {
    final c = make();
    await loaded(c);
    c.read(onboardingProvider.notifier)
      ..onLocation('/map')
      ..closeWelcome();
    await c.read(onboardingProvider.notifier).flush();

    await db.wipeCommunityCache();
    await db.wipeUserData();
    final session = c.read(sessionProvider.notifier) as _Session;
    session.set(const SessionSignedOut());
    expect(c.read(onboardingProvider).userId, isNull);
    session.set(const SessionSignedIn(_otherUser));
    await loaded(c);
    c.read(onboardingProvider.notifier).onLocation('/map');
    expect(c.read(onboardingProvider).welcome, WelcomeKind.full);
    c.read(onboardingProvider.notifier).closeWelcome();
    await c.read(onboardingProvider.notifier).flush();

    await db.wipeCommunityCache();
    await db.wipeUserData();
    session.set(const SessionSignedOut());
    session.set(const SessionSignedIn(testUser));
    await loaded(c);
    c.read(onboardingProvider.notifier).onLocation('/map');
    expect(c.read(onboardingProvider).welcome, isNull);
  });

  test('a missing target skips its whole group', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.startChapter(Chapters.capture);
    ctrl.next();
    expect(c.read(onboardingProvider).run?.current.id, 'practice');
    ctrl.skipMissing();
    expect(c.read(onboardingProvider).run?.current.id, 'after');
    ctrl.skipMissing();
    expect(c.read(onboardingProvider).run, isNull);
    final data = c.read(onboardingProvider).data;
    expect(data.progress(Chapters.capture).status, ChapterStatus.done);
    expect(data.tasks, contains(FirstStepTask.practice));
  });

  test('going back never crosses a navigation step', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.startChapter(Chapters.capture);
    ctrl.next();
    expect(c.read(onboardingProvider).run!.canGoBack, isFalse);
    ctrl.previous();
    expect(c.read(onboardingProvider).run?.current.id, 'practice');
    ctrl.next();
    expect(c.read(onboardingProvider).run!.canGoBack, isTrue);
    ctrl.previous();
    expect(c.read(onboardingProvider).run?.current.id, 'practice');
  });

  test('steps that do not apply to the account are left out of the count', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.startChapter(Chapters.account);
    var run = c.read(onboardingProvider).run!;
    expect(run.current.id, 'trash');
    expect((run.position, run.shown), (1, 5));
    expect(run.canGoBack, isFalse);
    ctrl.next();
    run = c.read(onboardingProvider).run!;
    expect((run.position, run.shown), (2, 5));
    expect(run.canGoBack, isTrue);

    final carded = make(
      user: _otherUser.copyWith(membershipCard: const MembershipCard(state: MembershipCardState.verified)),
    );
    await loaded(carded);
    carded.read(onboardingProvider.notifier).startChapter(Chapters.account);
    run = carded.read(onboardingProvider).run!;
    expect(run.current.id, 'card');
    expect((run.position, run.shown), (1, 6));
  });

  test('going back never returns to a step whose target was missing', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.startChapter(Chapters.map);
    ctrl.skipMissing();
    expect(c.read(onboardingProvider).run?.current.id, 'legend_open');
    expect(c.read(onboardingProvider).run!.canGoBack, isFalse);
    ctrl.next();
    ctrl.next();
    expect(c.read(onboardingProvider).run?.current.id, 'details');
    expect(c.read(onboardingProvider).run!.canGoBack, isTrue);
  });

  test('replay all chains every available chapter', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.replayAll();
    final seen = <String>[];
    while (c.read(onboardingProvider).run != null) {
      final run = c.read(onboardingProvider).run!;
      if (seen.isEmpty || seen.last != run.chapter) seen.add(run.chapter);
      ctrl.next();
    }
    expect(seen, [for (final ch in chaptersFor(testUser)) ch.id]);
    expect(seen, isNot(contains(Chapters.admin)));
  });

  test('a newer tutorial version re-offers only the new chapters', () async {
    await db.kvDao.setPref(
      tutorialPrefKey(testUser.id),
      const TutorialData(version: 0, welcome: {WelcomeKind.full}).encode(),
    );
    final c = make();
    await loaded(c);
    c.read(onboardingProvider.notifier).onLocation('/map');
    final state = c.read(onboardingProvider);
    expect(state.welcome, isNull);
    expect(state.offer, chaptersNewSince(0, chapterVersions()).first);
    expect(state.data.version, tutorialVersion);
  });

  test('first steps tick from real events', () async {
    final c = make();
    await loaded(c);
    final ctrl = c.read(onboardingProvider.notifier);
    ctrl.onLocation('/rules');
    ctrl.markTask(FirstStepTask.legend);
    expect(c.read(onboardingProvider).data.tasks, {FirstStepTask.rules, FirstStepTask.legend});
    (c.read(sessionProvider.notifier) as _Session).set(SessionSignedIn(testUser.copyWith(totpEnabled: true)));
    for (var i = 0; i < 20 && !c.read(onboardingProvider).data.tasks.contains(FirstStepTask.twoFactor); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.read(onboardingProvider).data.tasks, contains(FirstStepTask.twoFactor));
  });
}
