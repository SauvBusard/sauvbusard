import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/ui/map_tiles.dart';
import 'package:sauvbusard/features/map/map_models.dart';

import 'map_test_support.dart';

MapData _data() => MapData(
  observations: [
    MapObservation.fromJson(
      observationJson(
        'a',
        lat: 48.7,
        lon: 6.0,
        observedAt: '2026-06-10T08:00:00Z',
      ),
    ),
    MapObservation.fromJson(
      observationJson(
        'b',
        lat: 48.7,
        lon: 6.1,
        species: 'cyaneus',
        observedAt: '2026-05-10T08:00:00Z',
      ),
    ),
    MapObservation.fromJson(
      observationJson(
        'c',
        lat: 48.7,
        lon: 6.2,
        observedAt: '2025-05-10T08:00:00Z',
      ),
    ),
  ],
  nests: [
    MapNest.fromJson(nestJson('n1', lat: 48.8, lon: 6.0)),
    MapNest.fromJson(nestJson('n2', lat: 48.8, lon: 6.1, status: 'failed')),
    MapNest.fromJson(nestJson('n3', lat: 48.8, lon: 6.2, year: 2025)),
  ],
);

final _now = DateTime.utc(2026, 6, 15, 8);

void main() {
  test('no filter keeps everything', () {
    final v = applyFilters(_data(), const MapFilters(), _now);
    expect(v.observations, hasLength(3));
    expect(v.nests, hasLength(3));
  });

  test('hidden species removes observations and nests of that species', () {
    final v = applyFilters(
      _data(),
      const MapFilters(hiddenSpecies: {'pygargus'}),
      _now,
    );
    expect(v.observations.map((o) => o.id), ['b']);
    expect(v.nests, isEmpty);
  });

  test('nest status selection filters nests only', () {
    final v = applyFilters(
      _data(),
      const MapFilters(nestStatuses: {'protected'}),
      _now,
    );
    expect(v.nests.map((n) => n.id), ['n1', 'n3']);
    expect(v.observations, hasLength(3));
    final none = applyFilters(
      _data(),
      const MapFilters(nestStatuses: {}),
      _now,
    );
    expect(none.nests, isEmpty);
  });

  test('30 days, season and custom range change the result', () {
    final d30 = applyFilters(
      _data(),
      const MapFilters(period: MapPeriod.d30),
      _now,
    );
    expect(d30.observations.map((o) => o.id), ['a']);
    final season = applyFilters(
      _data(),
      const MapFilters(period: MapPeriod.season),
      _now,
    );
    expect(season.observations.map((o) => o.id), ['a', 'b']);
    expect(season.nests.map((n) => n.id), ['n1', 'n2']);
    final range = applyFilters(
      _data(),
      MapFilters(
        period: MapPeriod.range,
        from: DateTime(2026, 5, 1),
        to: DateTime(2026, 5, 31),
      ),
      _now,
    );
    expect(range.observations.map((o) => o.id), ['b']);
  });

  test('range upper bound includes the whole last day', () {
    final v = applyFilters(
      _data(),
      MapFilters(
        period: MapPeriod.range,
        from: DateTime(2026, 6, 10),
        to: DateTime(2026, 6, 10),
      ),
      _now,
    );
    expect(v.observations.map((o) => o.id), ['a']);
  });

  test('sector features parse polygons and multipolygons', () {
    final polygon = MapSector.fromFeature({
      'type': 'Feature',
      'id': 's1',
      'properties': {'name': 'SECTOR_NORD'},
      'geometry': {
        'type': 'Polygon',
        'coordinates': [
          [
            [6.0, 48.0],
            [6.1, 48.0],
            [6.1, 48.1],
            [6.0, 48.0],
          ],
        ],
      },
    });
    expect(polygon.name, 'SECTOR_NORD');
    expect(polygon.rings, hasLength(1));
    expect(polygon.rings.first.first.latitude, 48.0);
    expect(polygon.rings.first.first.longitude, 6.0);
    final multi = MapSector.fromFeature({
      'id': 's2',
      'properties': {'name': 'M'},
      'geometry': {
        'type': 'MultiPolygon',
        'coordinates': [
          [
            [
              [6.0, 48.0],
              [6.1, 48.0],
              [6.1, 48.1],
            ],
          ],
          [
            [
              [7.0, 48.0],
              [7.1, 48.0],
              [7.1, 48.1],
            ],
          ],
        ],
      },
    });
    expect(multi.rings, hasLength(2));
  });

  test('default filters show every nest status and plan basemap', () {
    const f = MapFilters();
    expect(f.nestStatuses, hasLength(8));
    expect(f.basemap, Basemap.plan);
  });
}
