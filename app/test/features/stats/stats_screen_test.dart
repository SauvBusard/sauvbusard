import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show ScaffoldMessenger, ScaffoldMessengerState;
import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/file_sharer.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/features/stats/stats_keys.dart';

import '../map/map_test_support.dart';

class _CapturingSharer implements FileSharer {
  final files = <String, Uint8List>{};

  @override
  Future<void> shareBytes({
    required String filename,
    required Uint8List bytes,
    required String mimeType,
  }) async {
    files[filename] = bytes;
  }

  @override
  Future<void> purge() async => files.clear();
}

Map<String, dynamic> _totals({int pairs = 12, int success = 5, double? rate = 0.625}) => {
      'species': null,
      'pairs_observed': pairs,
      'nests_located': 9,
      'nests_with_intervention': 7,
      'nests_failed': 3,
      'nests_success': success,
      'success_rate': rate,
      'fledged_total': 14,
      'fledged_thanks_to_protection': 10,
      'observations': 80,
      'observers': 6,
    };

Map<String, dynamic> _area(String code, String name) => {
      'code': code,
      'name': name,
      'observations': 40,
      'observers': 3,
      'nests': 6,
      'nests_success': 3,
      'nests_failed': 1,
      'success_rate': 0.75,
      'fledged_total': 8,
    };

final requests = <RequestOptions>[];

Future<({int status, Object? body})> _api(RequestOptions o) async {
  requests.add(o);
  switch (o.path) {
    case '/stats/summary':
      final dept = o.queryParameters['departement'];
      final species = o.queryParameters['species'];
      return (
        status: 200,
        body: {
          'year': 2026,
          'species': species == null
              ? [
                  {
                    'species': 'pygargus',
                    'pairs_observed': 8,
                    'nests_success': 3,
                    'nests_failed': 1,
                    'success_rate': 0.75,
                    'fledged_total': 9,
                  },
                ]
              : <Object>[],
          'totals': dept == '54'
              ? _totals(pairs: 7, success: 3, rate: 0.5)
              : species == 'cyaneus'
                  ? _totals(pairs: 4, success: 2, rate: null)
                  : _totals(),
        },
      );
    case '/stats/areas':
      return (
        status: 200,
        body: [_area('54', 'Meurthe-et-Moselle'), _area('55', 'Meuse')],
      );
    case '/stats/years':
      return (
        status: 200,
        body: [
          {
            'year': 2025,
            'observations': 70,
            'observers': 5,
            'nests': 10,
            'nests_success': 4,
            'nests_failed': 2,
            'success_rate': 0.667,
            'fledged_total': 9,
            'fledged_per_success': 2.25,
          },
          {
            'year': 2026,
            'observations': 80,
            'observers': 6,
            'nests': 12,
            'nests_success': 5,
            'nests_failed': 3,
            'success_rate': 0.625,
            'fledged_total': 14,
            'fledged_per_success': 2.8,
          },
        ],
      );
    case '/stats/phenology':
      return (
        status: 200,
        body: [
          {
            'week': 20,
            'observations': 5,
            'breeding_observations': 2,
            'laying': 1,
            'fledging': 0,
            'harvest': 0,
          },
          {
            'week': 26,
            'observations': 9,
            'breeding_observations': 6,
            'laying': 0,
            'fledging': 3,
            'harvest': 1,
          },
        ],
      );
    case '/stats/habitats':
      return (
        status: 200,
        body: [
          {
            'code': 'BLE',
            'nests': 6,
            'nests_success': 3,
            'nests_failed': 1,
            'success_rate': 0.75,
            'fledged_total': 7,
          },
          {
            'code': null,
            'nests': 2,
            'nests_success': 0,
            'nests_failed': 1,
            'success_rate': 0,
            'fledged_total': 0,
          },
        ],
      );
    case '/stats/protections':
      return (
        status: 200,
        body: [
          {
            'code': 'CAG',
            'nests': 5,
            'nests_success': 3,
            'nests_failed': 0,
            'success_rate': 1,
            'fledged_total': 8,
          },
        ],
      );
    case '/stats/effort':
      return (
        status: 200,
        body: {
          'months': [
            {
              'month': 5,
              'observers': 4,
              'observer_days': 12,
              'observations': 30,
              'nest_visits': 9,
              'observations_per_observer_day': 2.5,
            },
          ],
          'totals': {
            'month': null,
            'observers': 6,
            'observer_days': 20,
            'observations': 80,
            'nest_visits': 20,
            'observations_per_observer_day': 4,
          },
        },
      );
    case '/exports/observations.csv':
      return (status: 200, body: 'id,species\n1,pygargus\n');
    case '/exports/nests.csv':
      return (status: 200, body: 'id,species\n2,cyaneus\n');
  }
  return (status: 404, body: {'code': 'not_found', 'status': 404});
}

String _tile(WidgetTester tester, String name) => tester
    .widget<Text>(
      find.descendant(
        of: qa(StatsKeys.tile(name)),
        matching: find.byType(Text),
      ),
    )
    .data!;

void main() {
  late AppDatabase db;

  setUp(() {
    db = memoryDatabase();
    requests.clear();
  });
  tearDown(() => db.close());

  testWidgets('tiles follow the filters and six charts are titled',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _api));
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');

    expect(_tile(tester, 'pairs_observed'), '12');
    expect(_tile(tester, 'nests_success'), '5');
    expect(_tile(tester, 'fledged_total'), '14');
    expect(_tile(tester, 'success_rate'), '63\u00A0%');
    expect(find.textContaining('petit échantillon'), findsWidgets);
    expect(
      find.descendant(of: qa(StatsKeys.filterYear), matching: find.text('2026')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: qa(StatsKeys.filterArea),
        matching: find.text('Toutes les zones'),
      ),
      findsOneWidget,
    );
    await reveal(tester, StatsKeys.chart('species'));
    expect(qa(StatsKeys.chart('species')), findsOneWidget);
    final summary = requests.firstWhere((r) => r.path == '/stats/summary');
    expect(summary.queryParameters['year'], 2026);

    await tapKey(tester, StatsKeys.filterArea);
    await tapKey(tester, '${StatsKeys.filterArea}.option.54');
    expect(_tile(tester, 'pairs_observed'), '7');
    expect(requests.last.queryParameters['departement'] ?? '54', '54');

    await tapKey(tester, StatsKeys.filterArea);
    await tapKey(tester, '${StatsKeys.filterArea}.option.all');
    await tapKey(tester, StatsKeys.filterSpecies);
    await tapKey(tester, '${StatsKeys.filterSpecies}.option.cyaneus');
    expect(_tile(tester, 'pairs_observed'), '4');
    expect(_tile(tester, 'success_rate'), '—');
    expect(qa(StatsKeys.chart('species')), findsNothing);

    const titles = {
      'phenology': 'Phénologie (semaines ISO)',
      'areas': 'Zones',
      'habitats': 'Types de culture',
      'protections': 'Protections',
      'years': 'Années',
      'effort': 'Effort (activité mensuelle)',
    };
    for (final entry in titles.entries) {
      await reveal(tester, StatsKeys.chart(entry.key));
      expect(qa(StatsKeys.chart(entry.key)), findsOneWidget);
      expect(find.text(entry.value), findsOneWidget);
    }
    await disposeApp(tester);
  });

  testWidgets('data sheet shows the table behind a chart', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _api));
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');
    await tapKey(tester, StatsKeys.data('areas'));
    expect(qa(StatsKeys.dataSheet('areas')), findsOneWidget);
    expect(find.text('54 Meurthe-et-Moselle'), findsWidgets);
    expect(find.text('Réussite'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('empty filters offer a reset', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      appWith(db, (o) async {
        if (o.path == '/stats/summary') {
          return (
            status: 200,
            body: {
              'year': 2026,
              'species': <Object>[],
              'totals': _totals(pairs: 0, success: 0, rate: null)
                ..['fledged_total'] = 0
                ..['nests_located'] = 0
                ..['observations'] = 0,
            },
          );
        }
        if (o.path.startsWith('/stats/')) {
          return (
            status: 200,
            body: o.path == '/stats/effort'
                ? {'months': <Object>[], 'totals': <String, Object?>{}}
                : <Object>[],
          );
        }
        return (status: 404, body: {'code': 'not_found', 'status': 404});
      }),
    );
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');
    expect(qa(StatsKeys.empty), findsOneWidget);
    await tapKey(tester, StatsKeys.resetFilters);
    expect(
      find.descendant(
        of: qa(StatsKeys.filterYear),
        matching: find.text('Toutes les années'),
      ),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('PNG export shares a non empty image and CSV exports share files',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sharer = _CapturingSharer();
    await tester.pumpWidget(
      appWith(
        db,
        _api,
        session: const SessionSignedIn(_manager),
        extra: [fileSharerProvider.overrideWithValue(sharer)],
      ),
    );
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');

    await reveal(tester, StatsKeys.exportPng('phenology'));
    await tester.runAsync(() async {
      await tester.tap(qa(StatsKeys.exportPng('phenology')));
      await Future<void>.delayed(const Duration(milliseconds: 800));
    });
    await settle(tester);
    expect(sharer.files.keys, ['stats-phenology-2026.png']);
    final png = sharer.files.values.single;
    expect(png.length, greaterThan(1000));
    expect(png.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    expect(find.textContaining('stats-phenology-2026.png'), findsOneWidget);

    await tapKey(tester, StatsKeys.exportObservations);
    expect(sharer.files['observations.csv'], isNotNull);
    expect(
      String.fromCharCodes(sharer.files['observations.csv']!),
      'id,species\n1,pygargus\n',
    );
    final csvRequest =
        requests.firstWhere((r) => r.path == '/exports/observations.csv');
    expect(csvRequest.queryParameters['from'], '2026-01-01');
    expect(csvRequest.queryParameters['to'], '2026-12-31');

    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
        .removeCurrentSnackBar();
    await tester.pump();
    await tapKey(tester, StatsKeys.exportNests);
    expect(sharer.files['nests.csv'], isNotNull);
    final nestsRequest =
        requests.firstWhere((r) => r.path == '/exports/nests.csv');
    expect(nestsRequest.queryParameters['year'], 2026);
    expect(nestsRequest.queryParameters.containsKey('exact'), isFalse);
    await disposeApp(tester);
  });

  testWidgets('offline stats come from the cache with a notice', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _api));
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');
    expect(qa(StatsKeys.cacheNotice), findsNothing);
    await disposeApp(tester);

    await tester.pumpWidget(
      appWith(
        db,
        (o) async => throw DioException.connectionError(
          requestOptions: o,
          reason: 'offline',
        ),
      ),
    );
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');
    expect(qa(StatsKeys.cacheNotice), findsOneWidget);
    expect(_tile(tester, 'pairs_observed'), '12');
    await disposeApp(tester);
  });

  testWidgets('no cache and no network shows an error with retry',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      appWith(
        db,
        (o) async => throw DioException.connectionError(
          requestOptions: o,
          reason: 'offline',
        ),
      ),
    );
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');
    expect(qa(StatsKeys.loadError), findsOneWidget);
    expect(qa(StatsKeys.retry), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('the export card carries the conservation-use notice', (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(appWith(db, _api));
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');
    await reveal(tester, StatsKeys.exportsNotice);
    expect(qa(StatsKeys.exportObservations), findsNothing);
    expect(qa(StatsKeys.exportNests), findsNothing);
    expect(
      find.descendant(
        of: qa(StatsKeys.exportsReserved),
        matching: find.textContaining('réservés aux manageurs de données'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: qa(StatsKeys.exportsNotice),
        matching: find.text(
          'Usage de conservation uniquement : ne partagez pas les positions des nids.',
        ),
      ),
      findsOneWidget,
    );
    await disposeApp(tester);
  });

  testWidgets('a refused export shows the members-only message and shares nothing',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final sharer = _CapturingSharer();
    await tester.pumpWidget(
      appWith(
        db,
        (o) async {
          if (o.path.startsWith('/exports/')) {
            return (
              status: 403,
              body: {'status': 403, 'code': 'account_suspended', 'title': 'x'},
            );
          }
          if (o.path == '/me') {
            return (status: 200, body: {..._manager.toJson(), 'status': 'active'});
          }
          return _api(o);
        },
        session: const SessionSignedIn(_manager),
        extra: [fileSharerProvider.overrideWithValue(sharer)],
      ),
    );
    await settle(tester);
    await tapKey(tester, 'shell.nav.stats');
    await tapKey(tester, StatsKeys.exportObservations);

    expect(find.text('Réservé aux membres validés'), findsOneWidget);
    expect(sharer.files, isEmpty);
    await disposeApp(tester);
  });
}

const _manager = Me(
  id: '018f0000-0000-7000-8000-000000000009',
  pseudonym: 'gest_emma',
  displayName: null,
  role: 'data_manager',
  locale: 'fr',
  createdAt: null,
  coordinatorSectorIds: [],
  acceptedPrivacyPolicyVersion: '2026-12-01',
  consentRequired: false,
);
