import 'package:flutter_test/flutter_test.dart';
import 'package:sauvbusard/core/db/database.dart';
import 'package:sauvbusard/features/observations/mine_models.dart';

Observation _row(String id, DateTime at, {String? error}) => Observation(
  id: id,
  authorId: 'u',
  authorPseudonym: 'obs_alice',
  createdAt: at,
  updatedAt: at,
  observedAt: at,
  lat: 48.7,
  lon: 5.9,
  locationSource: 'gps',
  species: 'pygargus',
  sex: 'male',
  breedingIndex: 1,
  tagStatus: 'undefined',
  melanistic: false,
  count: 1,
  notes: '',
  locationPrecision: 'exact',
  sensitive: false,
  votesUp: 0,
  votesDown: 0,
  score: 0,
  syncError: error,
);

void main() {
  final now = DateTime(2026, 6, 15, 12);

  test('entries carry the right sync state', () {
    final rows = [
      _row('a', DateTime(2026, 6, 15, 9)),
      _row('b', DateTime(2026, 6, 15, 8), error: 'x'),
      _row('c', DateTime(2026, 6, 14, 8)),
    ];
    final entries = buildEntries(rows, {'a', 'b'}, {'c': 2});
    expect(entries.map((e) => e.sync), [
      MineSync.pending,
      MineSync.error,
      MineSync.sent,
    ]);
    expect(entries.last.photoCount, 2);
  });

  test('unsent media make a sent row pending and are counted', () {
    final rows = [_row('a', DateTime(2026, 6, 15, 9))];
    final entries = buildEntries(
      rows,
      const {},
      {'a': 3},
      videoCounts: {'a': 1},
      waitingPhotos: {'a': 2},
    );
    expect(entries.single.sync, MineSync.pending);
    expect(entries.single.waitingPhotos, 2);
    expect(entries.single.videoCount, 1);
    final done = buildEntries(rows, const {}, {'a': 3}, videoCounts: {'a': 1});
    expect(done.single.sync, MineSync.sent);
  });

  test('filters keep pending, errors and the current season', () {
    final entries = buildEntries(
      [
        _row('a', DateTime(2026, 6, 15, 9)),
        _row('b', DateTime(2026, 6, 15, 8), error: 'x'),
        _row('c', DateTime(2025, 6, 14, 8)),
      ],
      {'a'},
      const {},
    );
    List<String> ids(MineFilter f) => [
      for (final e in entries)
        if (matchesFilter(e, f, now)) e.id,
    ];
    expect(ids(MineFilter.all), ['a', 'b', 'c']);
    expect(ids(MineFilter.pending), ['a']);
    expect(ids(MineFilter.error), ['b']);
    expect(ids(MineFilter.season), ['a', 'b']);
  });

  test('entries are grouped by local day with relative labels', () {
    final entries = buildEntries(
      [
        _row('a', DateTime(2026, 6, 15, 9)),
        _row('b', DateTime(2026, 6, 15, 8)),
        _row('c', DateTime(2026, 6, 14, 18)),
        _row('d', DateTime(2026, 6, 10, 7)),
      ],
      const {},
      const {},
    );
    final days = groupByDay(
      entries,
      now,
      today: "Aujourd'hui",
      yesterday: 'Hier',
    );
    expect(days.map((d) => d.label), ["Aujourd'hui", 'Hier', '10 juin']);
    expect(days.map((d) => d.entries.length), [2, 1, 1]);
  });
}
