
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/app/app.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/app_prefs.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/map_providers.dart';
import 'package:sauvbusard/features/map/map_screen.dart' show mapTileLayerProvider;
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart';
import 'package:sauvbusard/features/onboarding/onboarding_keys.dart';
import 'package:sauvbusard/features/onboarding/tutorial_model.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';
import '../map/map_golden_support.dart';

const pendingUser = Me(
  id: '018f0000-0000-7000-8000-0000000000bb',
  pseudonym: 'obs_chloe',
  displayName: null,
  role: 'observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
  status: AccountStatus.pending,
);

const adminUser = Me(
  id: '018f0000-0000-7000-8000-0000000000ad',
  pseudonym: 'admin_dan',
  displayName: null,
  role: 'admin',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
  totpEnabled: true,
);

class OnboardingApp {
  OnboardingApp(this.db);

  final AppDatabase db;
  late ProviderContainer container;

  OnboardingController get controller => container.read(onboardingProvider.notifier);
  OnboardingState get state => container.read(onboardingProvider);
  GoRouterLike get router => GoRouterLike(container);
}

class GoRouterLike {
  GoRouterLike(this.container);

  final ProviderContainer container;

  void go(String path) => container.read(routerProvider).go(path);
  String get location => container.read(routerProvider).state.uri.path;
}

Future<void> pumpFrames(WidgetTester tester, {int count = 10, Duration step = const Duration(milliseconds: 100)}) async {
  for (var i = 0; i < count; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(step);
  }
}

Future<OnboardingApp> pumpOnboarding(
  WidgetTester tester, {
  required AppDatabase db,
  SbMode mode = SbMode.light,
  Size size = const Size(412, 892),
  double scale = 1,
  Me user = testUser,
  bool prompts = true,
  String appVersion = 'dev',
  TutorialData? data,
  bool reduceMotion = true,
  String? location,
  List<Override> extra = const [],
}) async {
  await loadBundledFonts();
  LocaleSettings.setLocale(AppLocale.fr);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reduceMotion);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  await tester.runAsync(() async {
    await db.kvDao.setPref(prefThemeMode, mode == SbMode.dark ? 'dark' : 'light');
    await db.kvDao.setPref(prefSunMode, '${mode == SbMode.sun}');
    if (data != null) await db.kvDao.setPref(tutorialPrefKey(user.id), data.encode());
  });
  final adapter = FakeAdapter((options) async => (status: 404, body: <String, Object?>{}));
  final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
  final app = OnboardingApp(db);
  await tester.pumpWidget(
    TranslationProvider(
      child: ProviderScope(
        overrides: [
          ...testOverrides(db, session: SessionSignedIn(user), onboardingPrompts: prompts, appVersion: appVersion),
          dioProvider.overrideWithValue(dio),
          mapTileLayerProvider.overrideWithValue((_) => stubTileLayer(mode)),
          remoteMapProvider.overrideWith(() => FixedRemote(sampleData())),
          localMapObservationsProvider.overrideWith((ref) => Stream.value(const [])),
          localMapNestsProvider.overrideWith((ref) => Stream.value(const [])),
          onlineProvider.overrideWith((ref) => Stream.value(true)),
          locationServiceProvider.overrideWithValue(
            FakeLocationService(position: const GeoFix(lat: 48.70, lon: 5.90, accuracyM: 12)),
          ),
          ...extra,
        ],
        child: const BusardApp(),
      ),
    ),
  );
  app.container = ProviderScope.containerOf(tester.element(find.byType(BusardApp)));
  await pumpFrames(tester, count: 8);
  if (location != null) {
    app.router.go(location);
    await pumpFrames(tester, count: 8);
  }
  return app;
}

Future<void> waitCard(WidgetTester tester, {int frames = 40}) async {
  for (var i = 0; i < frames; i++) {
    await pumpFrames(tester, count: 1);
    final card = find.byKey(const ValueKey(OnboardingKeys.card));
    if (card.evaluate().isNotEmpty) {
      final opacity = tester.widget<AnimatedOpacity>(
        find.ancestor(of: card, matching: find.byType(AnimatedOpacity)).first,
      );
      if (opacity.opacity == 1) {
        await pumpFrames(tester, count: 3);
        return;
      }
    }
  }
  fail('tutorial card never shown');
}

Finder qaKey(String key) => find.byKey(ValueKey<String>(key));

Future<void> dispose(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}
