import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/map/map_keys.dart';
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart';
import 'package:sauvbusard/features/onboarding/onboarding_keys.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';
import 'package:sauvbusard/features/stats/stats_keys.dart';

import '../auth/auth_support.dart' show problem, ok, userJson;
import '../map/map_test_support.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

  Future<({int status, Object? body})> denied(
    dynamic o, {
    String code = 'account_suspended',
    String me = 'active',
  }) async {
    if (o.path == '/me') return ok(userJson(status: me));
    if (o.path == '/reference') return ok({});
    return problem(403, code);
  }

  testWidgets('statistics explain that the data is reserved instead of showing an error',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, (o) => denied(o)));
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');

    expect(qa(StatsKeys.membersOnly), findsOneWidget);
    expect(find.text('Réservé aux membres validés'), findsOneWidget);
    expect(qa(StatsKeys.loadError), findsNothing);
    expect(qa(StatsKeys.cacheNotice), findsNothing);
    expect(qa(OnboardingKeys.help), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('a refused account never sees cached statistics', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await db.kvDao.putStatsCache(
      'stats:/stats/summary?year=2026',
      '{"year":2026,"species":[],"totals":{"pairs_observed":99}}',
      DateTime.utc(2026, 12, 22),
    );
    await tester.pumpWidget(appWith(db, (o) => denied(o)));
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');

    expect(qa(StatsKeys.membersOnly), findsOneWidget);
    expect(await db.select(db.statsCache).get(), isEmpty);
    await disposeApp(tester);
  });

  testWidgets('the map shows the explanation and keeps no sector or cached point',
      (tester) async {
    await db.into(db.publicNestsCache).insert(
          PublicNestsCacheCompanion.insert(id: 'n1', json: '{}', fetchedAt: DateTime.utc(2026)),
        );
    await db.kvDao.putReferenceCache(sectorsCacheKey, '{}', DateTime.utc(2026));
    await tester.pumpWidget(appWith(db, (o) => denied(o)));
    await settle(tester);

    expect(qa(MapKeys.membersOnly), findsOneWidget);
    expect(await db.select(db.publicNestsCache).get(), isEmpty);
    expect(await db.kvDao.referenceCacheEntry(sectorsCacheKey), isNull);
    expect(qa(MapKeys.cacheNotice), findsNothing);
    await disposeApp(tester);
  });

  testWidgets('no tutorial entry point over the members-only notice of the map', (tester) async {
    await db.kvDao.setPref(
      tutorialPrefKey(testUser.id),
      const TutorialData(version: tutorialVersion, welcome: {WelcomeKind.full, WelcomeKind.pending}).encode(),
    );
    await tester.pumpWidget(appWith(db, (o) => denied(o), onboardingPrompts: true));
    await settle(tester);

    expect(qa(MapKeys.membersOnly), findsOneWidget);
    expect(qa(OnboardingKeys.help), findsNothing);
    expect(qa(OnboardingKeys.firstSteps), findsNothing);
    await disposeApp(tester);
  });
}
