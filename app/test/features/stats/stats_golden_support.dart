import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:sauvbusard/app/shell.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/core/device/providers.dart';
import 'package:sauvbusard/core/sync/sync_engine.dart';
import 'package:sauvbusard/core/ui/ui.dart';
import 'package:sauvbusard/features/stats/stats_models.dart';
import 'package:sauvbusard/features/stats/stats_repository.dart';
import 'package:sauvbusard/features/stats/stats_screen.dart';
import 'package:sauvbusard/i18n/strings.g.dart';

import '../../core/ui/ui_test_support.dart';
import '../../support/test_app.dart';

Map<String, dynamic> totals({
  int pairs = 12,
  int success = 6,
  int failed = 3,
  double? rate = 0.667,
  int fledged = 18,
  int thanks = 14,
}) => {
  'pairs_observed': pairs,
  'nests_located': 9,
  'nests_with_intervention': 7,
  'nests_failed': failed,
  'nests_success': success,
  'success_rate': rate,
  'fledged_total': fledged,
  'fledged_thanks_to_protection': thanks,
  'observations': 86,
  'observers': 7,
};

Map<String, dynamic> species(
  String code,
  int pairs,
  int success,
  int failed,
  double? rate,
) => {
  'species': code,
  'pairs_observed': pairs,
  'nests_success': success,
  'nests_failed': failed,
  'success_rate': rate,
  'fledged_total': success * 3,
};

Map<String, dynamic> breakdown(
  String? code,
  int nests,
  int success,
  int failed,
) => {
  'code': code,
  'nests': nests,
  'nests_success': success,
  'nests_failed': failed,
  'success_rate': success + failed == 0 ? null : success / (success + failed),
  'fledged_total': success * 3,
};

StatsBundle sampleBundle({
  bool small = false,
  bool cached = false,
  bool empty = false,
}) {
  final summary = empty
      ? totals(
          pairs: 0,
          success: 0,
          failed: 0,
          rate: null,
          fledged: 0,
          thanks: 0,
        ).map((k, v) => MapEntry(k, v is int ? 0 : v))
      : small
      ? totals(pairs: 4, success: 1, failed: 1, rate: 0.5, fledged: 4, thanks: 4)
      : totals();
  return StatsBundle(
    totals: SummaryRow(summary),
    species: empty
        ? const []
        : [
            SpeciesRow(species('pygargus', 5, 3, 1, 0.75)),
            SpeciesRow(species('cyaneus', 4, 2, 1, 0.667)),
            SpeciesRow(species('aeruginosus', 2, 1, 1, 0.5)),
            SpeciesRow(species('macrourus', 1, 0, 0, null)),
          ],
    areas: empty
        ? const []
        : [
            AreaRow({
              'code': '54',
              'name': 'Meurthe-et-Moselle',
              'observations': 40,
              'nests': 6,
              'nests_success': 3,
              'nests_failed': 1,
              'fledged_total': 9,
              'success_rate': 0.75,
            }),
            AreaRow({
              'code': '55',
              'name': 'Meuse',
              'observations': 30,
              'nests': 4,
              'nests_success': 2,
              'nests_failed': 1,
              'fledged_total': 6,
              'success_rate': 0.667,
            }),
            AreaRow({
              'code': '88',
              'name': 'Vosges',
              'observations': 16,
              'nests': 2,
              'nests_success': 1,
              'nests_failed': 1,
              'fledged_total': 3,
              'success_rate': 0.5,
            }),
          ],
    years: empty
        ? const []
        : [
            for (final (y, n, s, f, fl) in [
              (2023, 9, 4, 3, 10),
              (2024, 12, 6, 3, 15),
              (2025, 10, 5, 3, 12),
              (2026, 12, 6, 3, 18),
            ])
              YearRow({
                'year': y,
                'observations': 70 + y - 2023,
                'nests': n,
                'nests_success': s,
                'nests_failed': f,
                'fledged_total': fl,
                'success_rate': s / (s + f),
              }),
          ],
    phenology: empty
        ? const []
        : [
            for (var w = 14; w <= 34; w++)
              WeekRow({
                'week': w,
                'observations': (w < 20 ? w - 13 : 34 - w) % 11 + 1,
                'breeding_observations': (w < 22 ? 0 : (w < 30 ? 6 - (w - 26).abs() : 1)),
                'laying': w >= 17 && w <= 24 ? 2 : 0,
                'fledging': w >= 27 && w <= 32 ? (w - 26) % 4 : 0,
                'harvest': w >= 28 && w <= 31 ? 1 : 0,
              }),
          ],
    habitats: empty
        ? const []
        : [
            for (var i = 0; i < 10; i++)
              BreakdownRow(
                breakdown(
                  [
                    'BLE',
                    'ORG',
                    'COL',
                    'PRA',
                    'LUZ',
                    'JAC',
                    'MAI',
                    'ORX',
                    'AUT',
                    null,
                  ][i],
                  10 - i,
                  (10 - i) ~/ 2,
                  (10 - i) ~/ 3,
                ),
              ),
          ],
    protections: empty
        ? const []
        : [
            BreakdownRow(breakdown('CAG', 5, 3, 0)),
            BreakdownRow(breakdown('NON', 3, 1, 1)),
          ],
    effort: empty
        ? const []
        : [
            for (var m = 4; m <= 8; m++)
              EffortRow({
                'month': m,
                'observers': 4,
                'observer_days': 8 + m,
                'observations': 6 + (m == 6 ? 30 : m * 3),
                'nest_visits': 5,
              }),
          ],
    cachedAt: cached ? DateTime(2026, 6, 14, 16, 20) : null,
  );
}

class StatsScenario {
  const StatsScenario({
    this.bundle,
    this.loading = false,
    this.fail = false,
    this.online = true,
  });

  final StatsBundle? bundle;
  final bool loading;
  final bool fail;
  final bool online;
}

Widget statsApp(
  SbMode mode,
  double scale,
  StatsScenario scenario, {
  required AppDatabase db,
  Size size = const Size(412, 892),
}) {
  LocaleSettings.setLocale(AppLocale.fr);
  final overrides = <Override>[
    ...testOverrides(db),
    statsBundleProvider.overrideWith((ref) async {
      if (scenario.loading) await Completer<void>().future;
      if (scenario.fail) throw StateError('offline');
      return scenario.bundle ?? sampleBundle();
    }),
    onlineProvider.overrideWith((ref) => Stream.value(scenario.online)),
    syncStatusProvider.overrideWith((ref) => Stream.value(0)),
    syncRefusedProvider.overrideWith((ref) => Stream.value(0)),
  ];
  return TranslationProvider(
    child: ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeFor(mode),
        home: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
          child: const AppShell(location: '/stats', child: StatsScreen()),
        ),
      ),
    ),
  );
}
