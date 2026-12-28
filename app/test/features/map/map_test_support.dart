import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/app.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';

export '../../support/fake_adapter.dart';
export '../../support/test_app.dart';

Finder qa(String key) => find.byKey(ValueKey<String>(key));

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(milliseconds: 10));
}

Future<void> reveal(WidgetTester tester, String key) async {
  if (qa(key).evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.fling(scrollable, const Offset(0, 100000), 100000);
    await tester.pumpAndSettle();
    if (qa(key).evaluate().isEmpty) {
      await tester.scrollUntilVisible(qa(key), 300, scrollable: scrollable);
    }
  }
  await tester.ensureVisible(qa(key));
  await tester.pump();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  await reveal(tester, key);
  await tester.tap(qa(key));
  await settle(tester);
}

Widget appWith(
  AppDatabase db,
  FakeHandler handler, {
  SessionState? session,
  bool onboardingPrompts = false,
  List<Override> extra = const [],
  bool fitTerritory = false,
}) {
  LocaleSettings.setLocale(AppLocale.fr);
  final dio = buildDio('http://test.local')
    ..httpClientAdapter = FakeAdapter(handler);
  return TranslationProvider(
    child: ProviderScope(
      overrides: [
        ...testOverrides(
          db,
          session: session ?? const SessionSignedIn(testUser),
          onboardingPrompts: onboardingPrompts,
          fitTerritory: fitTerritory,
        ),
        dioProvider.overrideWithValue(dio),
        ...extra,
      ],
      child: const BusardApp(),
    ),
  );
}

Map<String, dynamic> observationJson(
  String id, {
  required double lat,
  required double lon,
  String species = 'pygargus',
  String observedAt = '2026-06-01T08:00:00Z',
  int breeding = 1,
  String precision = 'exact',
  String pseudonym = 'obs_bruno',
}) => {
  'id': id,
  'lat': lat,
  'lon': lon,
  'species': species,
  'observed_at': observedAt,
  'breeding_index': breeding,
  'count': 1,
  'author_pseudonym': pseudonym,
  'score': 0.5,
  'votes_up': 2,
  'votes_down': 1,
  'location_precision': precision,
  'sensitive': breeding >= 3,
};

Map<String, dynamic> nestJson(
  String id, {
  required double lat,
  required double lon,
  String species = 'pygargus',
  String status = 'protected',
  String precision = 'exact',
  int year = 2026,
}) => {
  'id': id,
  'lat': lat,
  'lon': lon,
  'species': species,
  'status': status,
  'season_year': year,
  'author_pseudonym': 'obs_bruno',
  'location_precision': precision,
  'sheet_type': 'NID',
  'nest_type': 'birth',
  'harvest_precision': 'exact',
  'protection_method': 'CEL',
  'protection_moves': <int>[],
};

Future<void> insertCachedObservation(
  AppDatabase db,
  Map<String, dynamic> json,
  DateTime fetchedAt,
) async {
  await db
      .into(db.publicObservationsCache)
      .insert(
        PublicObservationsCacheCompanion.insert(
          id: json['id'] as String,
          json: jsonEncode(json),
          fetchedAt: fetchedAt,
        ),
      );
}
