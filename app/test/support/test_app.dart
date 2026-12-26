import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:sauvbusard/app/app.dart';
import 'package:sauvbusard/app/app_config.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/reference/territory.dart';
import 'package:sauvbusard/features/nests/places.dart';
import 'package:sauvbusard/features/onboarding/changelog.dart';
import 'package:sauvbusard/features/onboarding/onboarding_controller.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

const testUser = Me(
  id: '018f0000-0000-7000-8000-000000000001',
  pseudonym: 'obs_alice',
  displayName: null,
  role: 'observer',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);

class FakeSession extends SessionController {
  FakeSession(this.initial);

  final SessionState initial;

  @override
  SessionState build() => initial;
}

final Gazetteer testGazetteer = Gazetteer.decode(
  File(placesAsset).readAsBytesSync(),
);

AppDatabase memoryDatabase() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  return AppDatabase(NativeDatabase.memory());
}

List<Override> testOverrides(
  AppDatabase db, {
  SessionState session = const SessionSignedIn(testUser),
  bool onboardingPrompts = false,
  String appVersion = 'dev',
  bool fitTerritory = false,
}) {
  return [
    appConfigProvider.overrideWithValue(const AppConfig(fakeDevice: true)),
    appDatabaseProvider.overrideWithValue(db),
    sessionProvider.overrideWith(() => FakeSession(session)),
    syncAutoStartProvider.overrideWithValue(false),
    onboardingPromptsProvider.overrideWithValue(onboardingPrompts),
    appVersionProvider.overrideWithValue(appVersion),
    gazetteerProvider.overrideWith((ref) async => testGazetteer),
    if (!fitTerritory) territoryBoundsProvider.overrideWithValue(null),
  ];
}

Widget testApp(
  AppDatabase db, {
  SessionState? session,
  List<Override> overrides = const [],
}) {
  LocaleSettings.setLocale(AppLocale.fr);
  return TranslationProvider(
    child: ProviderScope(
      overrides: [
        ...testOverrides(
          db,
          session: session ?? const SessionSignedIn(testUser),
        ),
        ...overrides,
      ],
      child: const BusardApp(),
    ),
  );
}
