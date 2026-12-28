import 'package:flutter/foundation.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart' show Color;

import '../../core/db/database.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/ui/map_tiles.dart';

const nestStatusColors = <String, Color>{
  'suspected': Color(0xFF9E9E9E),
  'located': Color(0xFFF9A825),
  'marked': Color(0xFFEF6C00),
  'protected': Color(0xFF2E7D32),
  'fledged': Color(0xFF1565C0),
  'fledged_cleared': Color(0xFF00838F),
  'failed_protected': Color(0xFFD84315),
  'failed': Color(0xFF6D1B1B),
};

@immutable
class MapObservation {
  const MapObservation({
    required this.id,
    required this.lat,
    required this.lon,
    required this.species,
    required this.observedAt,
    required this.breedingIndex,
    required this.count,
    this.authorPseudonym,
    this.sex,
    this.score = 0,
    this.votesUp = 0,
    this.votesDown = 0,
  });

  factory MapObservation.fromJson(Map<String, dynamic> json) => MapObservation(
    id: json['id'] as String,
    lat: (json['lat'] as num).toDouble(),
    lon: (json['lon'] as num).toDouble(),
    species: json['species'] as String? ?? 'unknown',
    observedAt: DateTime.parse(json['observed_at'] as String).toUtc(),
    breedingIndex: (json['breeding_index'] as num?)?.toInt() ?? 1,
    count: (json['count'] as num?)?.toInt() ?? 1,
    authorPseudonym: json['author_pseudonym'] as String?,
    sex: json['sex'] as String?,
    score: (json['score'] as num?)?.toDouble() ?? 0,
    votesUp: (json['votes_up'] as num?)?.toInt() ?? 0,
    votesDown: (json['votes_down'] as num?)?.toInt() ?? 0,
  );

  factory MapObservation.fromRow(Observation o) => MapObservation(
    id: o.id,
    lat: o.lat,
    lon: o.lon,
    species: o.species,
    observedAt: o.observedAt.toUtc(),
    breedingIndex: o.breedingIndex,
    count: o.count,
    authorPseudonym: o.authorPseudonym,
    sex: o.sex,
    score: o.score,
    votesUp: o.votesUp,
    votesDown: o.votesDown,
  );

  final String id;
  final double lat;
  final double lon;
  final String species;
  final DateTime observedAt;
  final int breedingIndex;
  final int count;
  final String? authorPseudonym;
  final String? sex;
  final double score;
  final int votesUp;
  final int votesDown;
}

@immutable
class MapNest {
  const MapNest({
    required this.id,
    required this.lat,
    required this.lon,
    required this.species,
    required this.status,
    required this.seasonYear,
    this.authorPseudonym,
  });

  factory MapNest.fromJson(Map<String, dynamic> json) => MapNest(
    id: json['id'] as String,
    lat: (json['lat'] as num).toDouble(),
    lon: (json['lon'] as num).toDouble(),
    species: json['species'] as String? ?? 'unknown',
    status: json['status'] as String? ?? 'suspected',
    seasonYear: (json['season_year'] as num?)?.toInt() ?? 0,
    authorPseudonym: json['author_pseudonym'] as String?,
  );

  factory MapNest.fromRow(Nest n) => MapNest(
    id: n.id,
    lat: n.lat,
    lon: n.lon,
    species: n.species,
    status: n.status,
    seasonYear: n.seasonYear,
    authorPseudonym: n.authorPseudonym,
  );

  final String id;
  final double lat;
  final double lon;
  final String species;
  final String status;
  final int seasonYear;
  final String? authorPseudonym;
}

@immutable
class MapSector {
  const MapSector({required this.id, required this.name, required this.rings});

  factory MapSector.fromFeature(Map<String, dynamic> feature) {
    final geometry = feature['geometry'] as Map<String, dynamic>;
    final coordinates = geometry['coordinates'] as List<dynamic>;
    final polygons = geometry['type'] == 'MultiPolygon'
        ? [for (final p in coordinates) p as List<dynamic>]
        : [coordinates];
    final rings = <List<LatLng>>[];
    for (final polygon in polygons) {
      if (polygon.isEmpty) continue;
      rings.add([
        for (final c in polygon.first as List<dynamic>)
          LatLng(
            ((c as List<dynamic>)[1] as num).toDouble(),
            (c[0] as num).toDouble(),
          ),
      ]);
    }
    final properties =
        feature['properties'] as Map<String, dynamic>? ?? const {};
    return MapSector(
      id: feature['id']?.toString() ?? '',
      name: properties['name'] as String? ?? '',
      rings: rings,
    );
  }

  LatLng get labelPoint {
    final points = rings.first;
    var south = points.first.latitude;
    var north = south;
    var west = points.first.longitude;
    var east = west;
    for (final p in points) {
      if (p.latitude < south) south = p.latitude;
      if (p.latitude > north) north = p.latitude;
      if (p.longitude < west) west = p.longitude;
      if (p.longitude > east) east = p.longitude;
    }
    return LatLng((south + north) / 2, (west + east) / 2);
  }

  final String id;
  final String name;
  final List<List<LatLng>> rings;
}

@immutable
class MapData {
  const MapData({
    this.observations = const [],
    this.nests = const [],
    this.sectors = const [],
    this.fetchedAt,
    this.fromCache = false,
  });

  final List<MapObservation> observations;
  final List<MapNest> nests;
  final List<MapSector> sectors;
  final DateTime? fetchedAt;
  final bool fromCache;
}

enum MapPeriod { all, d30, season, range }

@immutable
class MapFilters {
  const MapFilters({
    this.hiddenSpecies = const {},
    this.nestStatuses = const {...codes.nestStatuses},
    this.sectors = false,
    this.period = MapPeriod.all,
    this.from,
    this.to,
    this.basemap = Basemap.plan,
  });

  final Set<String> hiddenSpecies;
  final Set<String> nestStatuses;
  final bool sectors;
  final MapPeriod period;
  final DateTime? from;
  final DateTime? to;
  final Basemap basemap;

  MapFilters copyWith({
    Set<String>? hiddenSpecies,
    Set<String>? nestStatuses,
    bool? sectors,
    MapPeriod? period,
    Object? from = _keep,
    Object? to = _keep,
    Basemap? basemap,
  }) {
    return MapFilters(
      hiddenSpecies: hiddenSpecies ?? this.hiddenSpecies,
      nestStatuses: nestStatuses ?? this.nestStatuses,
      sectors: sectors ?? this.sectors,
      period: period ?? this.period,
      from: identical(from, _keep) ? this.from : from as DateTime?,
      to: identical(to, _keep) ? this.to : to as DateTime?,
      basemap: basemap ?? this.basemap,
    );
  }

  static const _keep = Object();

  bool get hasLayerFilters =>
      hiddenSpecies.isNotEmpty ||
      period != MapPeriod.all ||
      from != null ||
      to != null ||
      nestStatuses.length != codes.nestStatuses.length;
}

@immutable
class VisibleMap {
  const VisibleMap({required this.observations, required this.nests});

  final List<MapObservation> observations;
  final List<MapNest> nests;
}

int parisOffsetHours(DateTime instant) {
  final utc = instant.toUtc();
  DateTime switchAt(int month) {
    var d = DateTime.utc(utc.year, month + 1, 0);
    while (d.weekday != DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return DateTime.utc(d.year, d.month, d.day, 1);
  }

  return !utc.isBefore(switchAt(3)) && utc.isBefore(switchAt(10)) ? 2 : 1;
}

DateTime parisMidnight(int year, int month, int day) {
  final midnight = DateTime.utc(year, month, day);
  return midnight.subtract(Duration(hours: parisOffsetHours(midnight)));
}

DateTime dayStart(DateTime d) => parisMidnight(d.year, d.month, d.day);

int parisYear(DateTime instant) {
  final utc = instant.toUtc();
  return utc.add(Duration(hours: parisOffsetHours(utc))).year;
}

({DateTime? from, DateTime? to}) periodBounds(MapFilters f, DateTime now) {
  switch (f.period) {
    case MapPeriod.all:
      return (from: null, to: null);
    case MapPeriod.d30:
      return (from: now.toUtc().subtract(const Duration(days: 30)), to: null);
    case MapPeriod.season:
      final year = parisYear(now);
      return (
        from: parisMidnight(year, 1, 1),
        to: parisMidnight(year + 1, 1, 1),
      );
    case MapPeriod.range:
      return (
        from: f.from == null ? null : dayStart(f.from!),
        to: f.to == null
            ? null
            : parisMidnight(f.to!.year, f.to!.month, f.to!.day + 1),
      );
  }
}

VisibleMap applyFilters(MapData data, MapFilters filters, DateTime now) {
  final bounds = periodBounds(filters, now);
  final from = bounds.from;
  final to = bounds.to;
  final observations = [
    for (final o in data.observations)
      if (!filters.hiddenSpecies.contains(o.species) &&
          (from == null || !o.observedAt.isBefore(from)) &&
          (to == null || o.observedAt.isBefore(to)))
        o,
  ];
  final nests = [
    for (final n in data.nests)
      if (!filters.hiddenSpecies.contains(n.species) &&
          filters.nestStatuses.contains(n.status) &&
          (from == null || n.seasonYear >= parisYear(from)) &&
          (to == null ||
              n.seasonYear <=
                  parisYear(to.subtract(const Duration(milliseconds: 1)))))
        n,
  ];
  return VisibleMap(observations: observations, nests: nests);
}
