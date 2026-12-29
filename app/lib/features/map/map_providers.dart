import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/daos.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/ui/map_tiles.dart' show Basemap;
import 'map_models.dart';

const _pageSize = 500;
const prefMapBasemap = 'map_basemap';
const _maxPages = 40;

Map<String, dynamic> _asMap(dynamic data) {
  if (data is String) return jsonDecode(data) as Map<String, dynamic>;
  return data as Map<String, dynamic>;
}

class MapFiltersNotifier extends Notifier<MapFilters> {
  bool _basemapChosen = false;

  @override
  MapFilters build() {
    _basemapChosen = false;
    Future<void>.microtask(_loadBasemap);
    return const MapFilters();
  }

  Future<void> _loadBasemap() async {
    final saved = await ref.read(kvDaoProvider).pref(prefMapBasemap);
    final basemap = Basemap.values.where((b) => b.name == saved).firstOrNull;
    if (basemap == null || _basemapChosen || !ref.mounted) return;
    state = state.copyWith(basemap: basemap);
  }

  void toggleSpecies(String code) {
    final hidden = {...state.hiddenSpecies};
    if (!hidden.remove(code)) hidden.add(code);
    state = state.copyWith(hiddenSpecies: hidden);
  }

  void toggleNestStatus(String status) {
    final selected = {...state.nestStatuses};
    if (!selected.remove(status)) selected.add(status);
    state = state.copyWith(nestStatuses: selected);
  }

  void setAllNests(bool value) {
    state = state.copyWith(
      nestStatuses: value ? {...MapFilters().nestStatuses} : <String>{},
    );
  }

  void setSectors(bool value) => state = state.copyWith(sectors: value);

  void setPeriod(MapPeriod period) {
    state = state.copyWith(period: period, from: null, to: null);
  }

  void setFrom(DateTime? date) {
    state = state.copyWith(period: MapPeriod.range, from: date);
  }

  void setTo(DateTime? date) {
    state = state.copyWith(period: MapPeriod.range, to: date);
  }

  void clearFrom() {
    state = state.copyWith(
      period: state.to == null ? MapPeriod.all : MapPeriod.range,
      from: null,
    );
  }

  void clearTo() {
    state = state.copyWith(
      period: state.from == null ? MapPeriod.all : MapPeriod.range,
      to: null,
    );
  }

  void restore(MapFilters previous) {
    state = previous.copyWith(basemap: state.basemap, sectors: state.sectors);
  }

  void setBasemap(Basemap value) {
    _basemapChosen = true;
    state = state.copyWith(basemap: value);
    unawaited(ref.read(kvDaoProvider).setPref(prefMapBasemap, value.name));
  }

  void reset() =>
      state = MapFilters(basemap: state.basemap, sectors: state.sectors);
}

final mapFiltersProvider = NotifierProvider<MapFiltersNotifier, MapFilters>(
  MapFiltersNotifier.new,
);

class RemoteMapNotifier extends AsyncNotifier<MapData> {
  @override
  Future<MapData> build() async {
    final access = ref.watch(
      currentUserProvider.select(
        (u) => u == null
            ? null
            : (id: u.id, usable: !u.isPending && !u.deletionPending),
      ),
    );
    if (access == null || !access.usable) return const MapData();
    ref.listen(onlineProvider, (previous, next) {
      if (previous?.value == false && next.value == true) refresh();
      if (previous?.value == true && next.value == false) showCached();
    });
    var pending = 0;
    final outbox = ref.read(outboxDaoProvider).watchCount().listen((count) {
      if (pending > 0 && count == 0) refresh();
      pending = count;
    });
    ref.onDispose(outbox.cancel);
    return _load();
  }

  Future<void> refresh() async {
    state = await AsyncValue.guard(_load);
  }

  Future<void> showCached() async {
    state = await AsyncValue.guard(_fromCache);
  }

  Future<MapData> _load() async {
    final session = ref.read(sessionProvider.notifier);
    try {
      return await _fetch();
    } on ApiException catch (e) {
      if (isMembershipDenial(e)) {
        await session.membershipDenied();
        rethrow;
      }
      return _fromCache();
    }
  }

  Future<List<Map<String, dynamic>>> _pages(String path) async {
    final api = ref.read(apiClientProvider);
    final items = <Map<String, dynamic>>[];
    String? cursor;
    for (var page = 0; page < _maxPages; page++) {
      final body = await api.get(
        path,
        _asMap,
        query: {'limit': _pageSize, 'cursor': ?cursor},
      );
      for (final item in body['items'] as List<dynamic>) {
        items.add(item as Map<String, dynamic>);
      }
      cursor = body['next_cursor'] as String?;
      if (cursor == null) break;
    }
    return items;
  }

  Future<MapData> _fetch() async {
    final api = ref.read(apiClientProvider);
    final now = ref.read(clockProvider).now().toUtc();
    final observations = await _pages('/observations');
    final nests = await _pages('/nests');
    final sectorsJson = await api.get('/sectors', _asMap);
    final db = ref.read(appDatabaseProvider);
    await db.transaction(() async {
      await db.delete(db.publicObservationsCache).go();
      await db.delete(db.publicNestsCache).go();
      await db.batch((b) {
        b.insertAll(db.publicObservationsCache, [
          for (final o in observations)
            PublicObservationsCacheCompanion.insert(
              id: o['id'] as String,
              json: jsonEncode(o),
              fetchedAt: now,
            ),
        ]);
        b.insertAll(db.publicNestsCache, [
          for (final n in nests)
            PublicNestsCacheCompanion.insert(
              id: n['id'] as String,
              json: jsonEncode(n),
              fetchedAt: now,
            ),
        ]);
      });
    });
    await ref
        .read(kvDaoProvider)
        .putReferenceCache(sectorsCacheKey, jsonEncode(sectorsJson), now);
    return MapData(
      observations: [for (final o in observations) MapObservation.fromJson(o)],
      nests: [for (final n in nests) MapNest.fromJson(n)],
      sectors: _sectors(sectorsJson),
      fetchedAt: now,
    );
  }

  Future<MapData> _fromCache() async {
    final db = ref.read(appDatabaseProvider);
    final observationRows = await db.select(db.publicObservationsCache).get();
    final nestRows = await db.select(db.publicNestsCache).get();
    final sectorsRow = await ref
        .read(kvDaoProvider)
        .referenceCacheEntry(sectorsCacheKey);
    DateTime? fetchedAt;
    final stamps = [
      for (final r in observationRows) r.fetchedAt,
      for (final r in nestRows) r.fetchedAt,
    ];
    for (final stamp in stamps) {
      if (fetchedAt == null || stamp.isAfter(fetchedAt)) fetchedAt = stamp;
    }
    return MapData(
      observations: [
        for (final r in observationRows)
          MapObservation.fromJson(jsonDecode(r.json) as Map<String, dynamic>),
      ],
      nests: [
        for (final r in nestRows)
          MapNest.fromJson(jsonDecode(r.json) as Map<String, dynamic>),
      ],
      sectors: sectorsRow == null
          ? const []
          : _sectors(jsonDecode(sectorsRow.json) as Map<String, dynamic>),
      fetchedAt: fetchedAt ?? sectorsRow?.fetchedAt,
      fromCache: true,
    );
  }

  List<MapSector> _sectors(Map<String, dynamic> collection) => [
    for (final f in (collection['features'] as List<dynamic>? ?? const []))
      MapSector.fromFeature(f as Map<String, dynamic>),
  ];
}

final remoteMapProvider = AsyncNotifierProvider<RemoteMapNotifier, MapData>(
  RemoteMapNotifier.new,
  retry: (count, error) => isMembershipDenial(error)
      ? null
      : ProviderContainer.defaultRetry(count, error),
);

final localMapObservationsProvider = StreamProvider<List<Observation>>(
  (ref) => ref.watch(observationsDaoProvider).watchLive(),
);

final localMapNestsProvider = StreamProvider<List<Nest>>(
  (ref) => ref.watch(nestsDaoProvider).watchLiveNests(),
);

final locallyDeletedIdsProvider = StreamProvider<Set<String>>((ref) {
  final db = ref.watch(appDatabaseProvider);
  final query = db.customSelect(
    'SELECT id FROM observations WHERE deleted_at IS NOT NULL '
    'UNION SELECT id FROM nests WHERE deleted_at IS NOT NULL',
    readsFrom: {db.observations, db.nests},
  );
  return query.watch().map(
    (rows) => {for (final r in rows) r.read<String>('id')},
  );
});

final mapDataProvider = Provider<MapData>((ref) {
  final remote = ref.watch(remoteMapProvider).value ?? const MapData();
  final localObservations =
      ref.watch(localMapObservationsProvider).value ?? const <Observation>[];
  final localNests = ref.watch(localMapNestsProvider).value ?? const <Nest>[];
  final localObservationIds = {for (final o in localObservations) o.id};
  final localNestIds = {for (final n in localNests) n.id};
  final deleted =
      ref.watch(locallyDeletedIdsProvider).value ?? const <String>{};
  return MapData(
    observations: [
      for (final o in localObservations) MapObservation.fromRow(o),
      for (final o in remote.observations)
        if (!localObservationIds.contains(o.id) && !deleted.contains(o.id)) o,
    ],
    nests: [
      for (final n in localNests) MapNest.fromRow(n),
      for (final n in remote.nests)
        if (!localNestIds.contains(n.id) && !deleted.contains(n.id)) n,
    ],
    sectors: remote.sectors,
    fetchedAt: remote.fetchedAt,
    fromCache: remote.fromCache,
  );
});

final visibleMapProvider = Provider<VisibleMap>((ref) {
  final data = ref.watch(mapDataProvider);
  final filters = ref.watch(mapFiltersProvider);
  return applyFilters(data, filters, ref.watch(clockProvider).now());
});

final mapPendingObservationIdsProvider = StreamProvider<Set<String>>(
  (ref) =>
      ref.watch(outboxDaoProvider).watchPendingIds(OutboxEntity.observation),
);

class NewMarkerNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void mark(String id) => state = id;

  void clear(String id) {
    if (state == id) state = null;
  }
}

final newMarkerProvider = NotifierProvider<NewMarkerNotifier, String?>(
  NewMarkerNotifier.new,
);
