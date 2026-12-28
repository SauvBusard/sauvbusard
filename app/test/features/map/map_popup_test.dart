import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/core/api/problem.dart';
import 'package:sauvbusard/core/device/location_service.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/map/join_screen.dart';
import 'package:sauvbusard/features/map/map_keys.dart';
import 'package:sauvbusard/features/map/map_markers.dart';
import 'package:sauvbusard/features/map/map_models.dart';
import 'package:sauvbusard/features/map/map_popup.dart';
import 'package:sauvbusard/features/map/map_stack_sheet.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import 'map_golden_support.dart';
import 'map_test_support.dart';

Finder _qa(String key) => find.byKey(ValueKey<String>(key));

Widget _routed(Widget Function(BuildContext) home, List<String> pushed) {
  LocaleSettings.setLocale(AppLocale.fr);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, _) => Scaffold(body: Builder(builder: home)),
      ),
      GoRoute(
        path: '/join/:id',
        builder: (_, state) {
          pushed.add(state.uri.toString());
          return const Text('JOIN');
        },
      ),
    ],
  );
  return TranslationProvider(
    child: MaterialApp.router(
      theme: themeFor(SbMode.light),
      routerConfig: router,
    ),
  );
}

void main() {
  setUpAll(loadBundledFonts);

  testWidgets('popup has no exact position pill and offers join', (
    tester,
  ) async {
    final pushed = <String>[];
    await tester.pumpWidget(
      _routed(
        (_) => MapPopup(
          item: MapItem.observation(obs('A', 48.1, 6.1)),
          onClose: () {},
        ),
        pushed,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Position exacte'), findsNothing);
    expect(find.textContaining('indice 1'), findsOneWidget);
    expect(_qa(MapKeys.popupBack), findsNothing);
    await tester.tap(_qa(MapKeys.popupJoin));
    await tester.pumpAndSettle();
    expect(pushed, ['/join/A']);
  });

  testWidgets('popup join of a nest carries its kind', (tester) async {
    final pushed = <String>[];
    await tester.pumpWidget(
      _routed(
        (_) =>
            MapPopup(item: MapItem.nest(nest('N', 48.1, 6.1)), onClose: () {}),
        pushed,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(_qa(MapKeys.popupJoin));
    await tester.pumpAndSettle();
    expect(pushed, ['/join/N?kind=nest']);
  });

  testWidgets('popup shows the back control only with onBack', (tester) async {
    var back = 0;
    await tester.pumpWidget(
      _routed(
        (_) => MapPopup(
          item: MapItem.observation(obs('A', 48.1, 6.1)),
          onClose: () {},
          onBack: () => back++,
        ),
        [],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.getSize(_qa(MapKeys.popupBack)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(_qa(MapKeys.popupBack));
    expect(back, 1);
  });

  testWidgets('popup flags an unsent observation', (tester) async {
    await tester.pumpWidget(
      _routed(
        (_) => MapPopup(
          item: MapItem.observation(obs('A', 48.1, 6.1)),
          onClose: () {},
          unsynced: true,
        ),
        [],
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester.widget<SbSpeciesBadge>(find.byType(SbSpeciesBadge)).unsynced,
      isTrue,
    );
  });

  testWidgets('popup body scrolls under a height cap', (tester) async {
    await tester.pumpWidget(
      _routed(
        (_) => ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 180),
          child: MapPopup(
            item: MapItem.observation(obs('A', 48.1, 6.1)),
            onClose: () {},
          ),
        ),
        [],
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('stack lists nests first, then observations newest first', (
    tester,
  ) async {
    final older = MapObservation(
      id: 'OLD',
      lat: 48.1,
      lon: 6.1,
      species: 'pygargus',
      observedAt: DateTime.utc(2026, 5, 1, 8, 15),
      breedingIndex: 3,
      count: 1,
      authorPseudonym: 'obs_bruno',
      sex: 'female',
    );
    final group = MapGroup(48.1, 6.1, [
      MapItem.observation(older),
      MapItem.observation(obs('NEW', 48.1, 6.1)),
      MapItem.nest(nest('N', 48.1, 6.1)),
    ]);
    await tester.pumpWidget(
      _routed(
        (context) => TextButton(
          onPressed: () =>
              showMapStackSheet(context, group, pending: const {}, me: null),
          child: const Text('open'),
        ),
        [],
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Nids'), findsOneWidget);
    expect(find.text('Observations'), findsOneWidget);
    final ys = [
      tester.getTopLeft(find.text('Nids')).dy,
      tester.getTopLeft(_qa(MapKeys.stackItem('N'))).dy,
      tester.getTopLeft(find.text('Observations')).dy,
      tester.getTopLeft(_qa(MapKeys.stackItem('NEW'))).dy,
      tester.getTopLeft(_qa(MapKeys.stackItem('OLD'))).dy,
    ];
    expect(ys, [...ys]..sort());
    expect(find.textContaining('indice 3'), findsOneWidget);
    expect(find.textContaining('Femelle'), findsOneWidget);
    expect(
      tester.getSize(_qa(MapKeys.stackClose)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(_qa(MapKeys.stackClose));
    await tester.pumpAndSettle();
    expect(_qa(MapKeys.stackSheet), findsNothing);
  });

  group('join', () {
    Future<FakeLocationService> pumpJoin(
      WidgetTester tester, {
      required Future<JoinTarget?> Function() target,
      LocationPermissionState permission = LocationPermissionState.granted,
    }) async {
      LocaleSettings.setLocale(AppLocale.fr);
      final db = memoryDatabase();
      addTearDown(db.close);
      final location = FakeLocationService(permission: permission);
      final router = GoRouter(
        initialLocation: '/join/J',
        routes: [
          GoRoute(path: '/map', builder: (_, _) => const Text('MAP')),
          GoRoute(
            path: '/join/:id',
            builder: (_, _) => const JoinScreen(id: 'J'),
          ),
        ],
      );
      final overrides = <Override>[
        ...testOverrides(db),
        joinTargetProvider.overrideWith((ref, id) => target()),
        onlineProvider.overrideWith((ref) => Stream.value(true)),
        syncStatusProvider.overrideWith((ref) => Stream.value(0)),
        syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
        locationServiceProvider.overrideWithValue(location),
      ];
      await tester.pumpWidget(
        TranslationProvider(
          child: ProviderScope(
            overrides: overrides,
            child: MaterialApp.router(
              theme: themeFor(SbMode.light),
              routerConfig: router,
            ),
          ),
        ),
      );
      await settle(tester);
      return location;
    }

    testWidgets('not found offers a way back to the map', (tester) async {
      await pumpJoin(tester, target: () async => null);
      expect(find.text('Observation introuvable'), findsOneWidget);
      await tester.tap(_qa(MapKeys.joinBackToMap));
      await settle(tester);
      expect(find.text('MAP'), findsOneWidget);
    });

    testWidgets('a network failure names the missing connection', (
      tester,
    ) async {
      await pumpJoin(
        tester,
        target: () async => throw const ApiException.network(),
      );
      expect(find.text('Pas de connexion réseau'), findsOneWidget);
      expect(_qa(MapKeys.joinRetry), findsOneWidget);
    });

    testWidgets('a lost position can be retried', (tester) async {
      final location = await pumpJoin(
        tester,
        target: () async =>
            const JoinTarget(lat: 48.7, lon: 5.9, species: 'pygargus'),
        permission: LocationPermissionState.denied,
      );
      expect(find.textContaining('Position indisponible'), findsOneWidget);
      location.setPermission(LocationPermissionState.granted);
      await tester.tap(_qa(MapKeys.joinRetryPosition));
      await settle(tester);
      expect(_qa(MapKeys.joinDistance), findsOneWidget);
    });
  });
}
