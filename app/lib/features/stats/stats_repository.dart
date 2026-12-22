import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import 'stats_models.dart';

class StatsFiltersNotifier extends Notifier<StatsFilters> {
  @override
  StatsFilters build() =>
      StatsFilters(year: ref.read(clockProvider).now().year);

  void setYear(int? year) => state = state.copyWith(year: year);
  void setArea(String area) => state = state.copyWith(area: area);
  void setSpecies(String? species) => state = state.copyWith(species: species);
  void reset() => state = const StatsFilters();
}

final statsFiltersProvider =
    NotifierProvider<StatsFiltersNotifier, StatsFilters>(StatsFiltersNotifier.new);

dynamic _decode(dynamic data) => data is String ? jsonDecode(data) : data;

Map<String, dynamic> exportQuery(StatsFilters f, {bool dated = false}) => {
      if (f.species != null) 'species': f.species,
      if (f.departement != null) 'departement': f.departement,
      if (dated && f.year != null) 'from': '${f.year}-01-01',
      if (dated && f.year != null) 'to': '${f.year}-12-31',
      if (!dated && f.year != null) 'year': f.year,
    };

class StatsRepository {
  StatsRepository(this._ref);

  final Ref _ref;
  final List<DateTime> _cachedStamps = [];

  Future<dynamic> _get(String path, Map<String, dynamic> query) async {
    final kv = _ref.read(kvDaoProvider);
    final api = _ref.read(apiClientProvider);
    final session = _ref.read(sessionProvider.notifier);
    final clock = _ref.read(clockProvider);
    final keys = query.keys.toList()..sort();
    final key = 'stats:$path?${[for (final k in keys) '$k=${query[k]}'].join('&')}';
    try {
      final json = await api.get(path, _decode, query: query);
      await kv.putStatsCache(key, jsonEncode(json), clock.now());
      return json;
    } on ApiException catch (e) {
      if (isMembershipDenial(e)) {
        await session.membershipDenied();
        rethrow;
      }
      final cached = await kv.statsCacheEntry(key);
      if (cached == null) rethrow;
      _cachedStamps.add(cached.fetchedAt);
      return jsonDecode(cached.json);
    }
  }

  Future<StatsBundle> load(StatsFilters f) async {
    final year = f.year;
    final base = {
      if (f.species != null) 'species': f.species,
      if (f.departement != null) 'departement': f.departement,
    };
    final yearly = {...base, 'year': ?year};
    final results = await Future.wait([
      _get('/stats/summary', yearly),
      _get('/stats/areas', {
        'level': 'departement',
        'year': ?year,
        'species': ?f.species,
      }),
      _get('/stats/years', base),
      _get('/stats/phenology', yearly),
      _get('/stats/habitats', yearly),
      _get('/stats/protections', yearly),
      _get('/stats/effort', {
        'year': ?year,
        'departement': ?f.departement,
      }),
    ]);
    List<T> rows<T>(dynamic json, T Function(Map<String, dynamic>) build) => [
          for (final r in json as List<dynamic>) build(r as Map<String, dynamic>),
        ];
    final effort = results[6] as Map<String, dynamic>;
    final stamps = [..._cachedStamps]..sort();
    return StatsBundle(
      totals: SummaryRow(
        (results[0] as Map<String, dynamic>)['totals'] as Map<String, dynamic>,
      ),
      species: [
        for (final r in ((results[0] as Map<String, dynamic>)['species'] as List<dynamic>? ?? const []))
          SpeciesRow(r as Map<String, dynamic>),
      ],
      areas: rows(results[1], AreaRow.new),
      years: rows(results[2], YearRow.new),
      phenology: rows(results[3], WeekRow.new),
      habitats: rows(results[4], BreakdownRow.new),
      protections: rows(results[5], BreakdownRow.new),
      effort: rows(effort['months'], EffortRow.new),
      cachedAt: stamps.isEmpty ? null : stamps.first,
    );
  }
}

final statsBundleProvider = FutureProvider.autoDispose<StatsBundle>((ref) {
  final filters = ref.watch(statsFiltersProvider);
  ref.listen(onlineProvider, (previous, next) {
    if (previous?.value == false && next.value == true) ref.invalidateSelf();
  });
  return StatsRepository(ref).load(filters);
}, retry: (_, _) => null);
