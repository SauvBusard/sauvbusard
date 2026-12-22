import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/app.dart';
import 'package:sauvbusard/app/router.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import 'fake_adapter.dart';
import 'test_app.dart';

class FeatureApp {
  FeatureApp(this.db, this.handler, {SessionState? session, this.extra = const []})
      : adapter = FakeAdapter(handler),
        session = session ?? const SessionSignedIn(testUser);

  final AppDatabase db;
  final FakeHandler handler;
  final FakeAdapter adapter;
  final SessionState session;
  final List<Override> extra;

  Widget build() {
    LocaleSettings.setLocale(AppLocale.fr);
    final dio = buildDio('http://test/api/v1')..httpClientAdapter = adapter;
    return TranslationProvider(
      child: ProviderScope(
        overrides: [
          ...testOverrides(db, session: session),
          dioProvider.overrideWithValue(dio),
          ...extra,
        ],
        child: const BusardApp(),
      ),
    );
  }

  Future<void> open(WidgetTester tester, String location) async {
    await tester.pumpWidget(build());
    await settle(tester);
    final context = tester.element(find.byType(BusardApp));
    ProviderScope.containerOf(context).read(routerProvider).go(location);
    await settle(tester);
  }

  List<RequestOptions> requestsTo(String path, {String? method}) => [
        for (final r in adapter.requests)
          if (r.uri.path.endsWith(path) && (method == null || r.method == method)) r,
      ];

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(BusardApp)));
}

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

Finder qa(String key) => find.byKey(ValueKey<String>(key));
