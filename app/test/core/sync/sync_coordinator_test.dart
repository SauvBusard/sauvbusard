import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/app/app_config.dart';
import 'package:sauvbusard/core/api/api_client.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/auth/token_manager.dart';
import 'package:sauvbusard/core/auth/token_store.dart';
import 'package:sauvbusard/core/db/db_provider.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';

import '../../support/fake_adapter.dart';
import '../../support/test_app.dart';

void main() {
  testWidgets('a sync started during a widget build neither throws nor is lost', (tester) async {
    final db = memoryDatabase();
    addTearDown(db.close);
    var started = false;
    final session = FakeSession(const SessionSignedIn(testUser));
    final dio = buildDio('http://test/api/v1')
      ..httpClientAdapter = FakeAdapter((options) async => (
            status: 200,
            body: options.uri.path.endsWith('/sync/pull')
                ? {
                    'observations': <Object?>[],
                    'nests': <Object?>[],
                    'nest_visits': <Object?>[],
                    'nest_chicks': <Object?>[],
                    'has_more': false,
                  }
                : {'results': <Object?>[]},
          ));
    final tokens = TokenManager(
      store: MemoryTokenStore(),
      refreshDio: buildDio('http://test/api/v1'),
    );
    final container = ProviderContainer(
      overrides: [
        appConfigProvider.overrideWithValue(const AppConfig(fakeDevice: true)),
        appDatabaseProvider.overrideWithValue(db),
        sessionProvider.overrideWith(() => session),
        apiClientProvider.overrideWithValue(ApiClient(dio: dio, tokens: tokens)),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: Consumer(
          builder: (context, ref, _) {
            ref.watch(sessionProvider);
            if (!started) {
              started = true;
              ref.read(syncEngineProvider).syncNow();
            }
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));

    await tester.pump(const Duration(milliseconds: 10));
    expect(tester.takeException(), isNull);
    expect(container.read(syncPhaseProvider), SyncPhase.upToDate);
  });
}
