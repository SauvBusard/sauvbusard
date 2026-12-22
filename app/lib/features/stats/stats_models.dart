import 'package:flutter/foundation.dart';

@immutable
class StatsFilters {
  const StatsFilters({this.year, this.area = allAreas, this.species});

  static const allAreas = 'all';

  final int? year;
  final String area;
  final String? species;

  String? get departement => area == allAreas ? null : area;

  StatsFilters copyWith({
    Object? year = _keep,
    String? area,
    Object? species = _keep,
  }) {
    return StatsFilters(
      year: identical(year, _keep) ? this.year : year as int?,
      area: area ?? this.area,
      species: identical(species, _keep) ? this.species : species as String?,
    );
  }

  static const _keep = Object();

  @override
  bool operator ==(Object other) =>
      other is StatsFilters &&
      other.year == year &&
      other.area == area &&
      other.species == species;

  @override
  int get hashCode => Object.hash(year, area, species);
}

const smallSampleThreshold = 10;

bool isSmallSample(int finished) => finished < smallSampleThreshold;

int _i(Map<String, dynamic> j, String k) => (j[k] as num?)?.toInt() ?? 0;
double? _d(Map<String, dynamic> j, String k) => (j[k] as num?)?.toDouble();

@immutable
class SummaryRow {
  const SummaryRow(this.json);

  final Map<String, dynamic> json;

  int get pairsObserved => _i(json, 'pairs_observed');
  int get nestsLocated => _i(json, 'nests_located');
  int get nestsWithIntervention => _i(json, 'nests_with_intervention');
  int get nestsFailed => _i(json, 'nests_failed');
  int get nestsSuccess => _i(json, 'nests_success');
  double? get successRate => _d(json, 'success_rate');
  int get fledgedTotal => _i(json, 'fledged_total');
  int get fledgedThanksToProtection => _i(json, 'fledged_thanks_to_protection');
  int get observations => _i(json, 'observations');
  int get observers => _i(json, 'observers');
  int get finishedNests => nestsSuccess + nestsFailed;
  bool get isEmpty =>
      pairsObserved == 0 &&
      nestsLocated == 0 &&
      observations == 0 &&
      fledgedTotal == 0;
}

@immutable
class SpeciesRow {
  SpeciesRow(Map<String, dynamic> j)
      : code = j['species'] as String?,
        pairsObserved = _i(j, 'pairs_observed'),
        nestsSuccess = _i(j, 'nests_success'),
        nestsFailed = _i(j, 'nests_failed'),
        fledgedTotal = _i(j, 'fledged_total'),
        successRate = _d(j, 'success_rate');

  final String? code;
  final int pairsObserved;
  final int nestsSuccess;
  final int nestsFailed;
  final int fledgedTotal;
  final double? successRate;
}

@immutable
class AreaRow {
  AreaRow(Map<String, dynamic> j)
      : code = j['code'] as String? ?? '',
        name = j['name'] as String? ?? '',
        observations = _i(j, 'observations'),
        nests = _i(j, 'nests'),
        nestsSuccess = _i(j, 'nests_success'),
        nestsFailed = _i(j, 'nests_failed'),
        fledgedTotal = _i(j, 'fledged_total'),
        successRate = _d(j, 'success_rate');

  final String code;
  final String name;
  final int observations;
  final int nests;
  final int nestsSuccess;
  final int nestsFailed;
  final int fledgedTotal;
  final double? successRate;
}

@immutable
class YearRow {
  YearRow(Map<String, dynamic> j)
      : year = _i(j, 'year'),
        observations = _i(j, 'observations'),
        nests = _i(j, 'nests'),
        nestsSuccess = _i(j, 'nests_success'),
        nestsFailed = _i(j, 'nests_failed'),
        fledgedTotal = _i(j, 'fledged_total'),
        successRate = _d(j, 'success_rate');

  final int year;
  final int observations;
  final int nests;
  final int nestsSuccess;
  final int nestsFailed;
  final int fledgedTotal;
  final double? successRate;
}

@immutable
class WeekRow {
  WeekRow(Map<String, dynamic> j)
      : week = _i(j, 'week'),
        observations = _i(j, 'observations'),
        breeding = _i(j, 'breeding_observations'),
        laying = _i(j, 'laying'),
        fledging = _i(j, 'fledging'),
        harvest = _i(j, 'harvest');

  final int week;
  final int observations;
  final int breeding;
  final int laying;
  final int fledging;
  final int harvest;
}

@immutable
class BreakdownRow {
  BreakdownRow(Map<String, dynamic> j)
      : code = j['code'] as String?,
        nests = _i(j, 'nests'),
        nestsSuccess = _i(j, 'nests_success'),
        nestsFailed = _i(j, 'nests_failed'),
        fledgedTotal = _i(j, 'fledged_total'),
        successRate = _d(j, 'success_rate');

  final String? code;
  final int nests;
  final int nestsSuccess;
  final int nestsFailed;
  final int fledgedTotal;
  final double? successRate;
}

@immutable
class EffortRow {
  EffortRow(Map<String, dynamic> j)
      : month = (j['month'] as num?)?.toInt(),
        observers = _i(j, 'observers'),
        observerDays = _i(j, 'observer_days'),
        observations = _i(j, 'observations'),
        nestVisits = _i(j, 'nest_visits');

  final int? month;
  final int observers;
  final int observerDays;
  final int observations;
  final int nestVisits;
}

@immutable
class StatsBundle {
  const StatsBundle({
    required this.totals,
    this.species = const [],
    required this.areas,
    required this.years,
    required this.phenology,
    required this.habitats,
    required this.protections,
    required this.effort,
    this.cachedAt,
  });

  final SummaryRow totals;
  final List<SpeciesRow> species;
  final List<AreaRow> areas;
  final List<YearRow> years;
  final List<WeekRow> phenology;
  final List<BreakdownRow> habitats;
  final List<BreakdownRow> protections;
  final List<EffortRow> effort;
  final DateTime? cachedAt;
}
