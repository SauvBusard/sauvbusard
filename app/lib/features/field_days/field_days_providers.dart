import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import 'field_day_estimate.dart';

const prefFieldDayCardDismissed = 'field_day_card_dismissed';

@immutable
class DayActivity {
  const DayActivity({required this.entries, required this.points});

  final int entries;
  final List<FieldPoint> points;
}

({DateTime start, DateTime end})? _localRange(String day) {
  final parsed = DateTime.tryParse(day);
  if (parsed == null) return null;
  final start = DateTime(parsed.year, parsed.month, parsed.day);
  final end = DateTime(parsed.year, parsed.month, parsed.day + 1);
  return (start: start.toUtc(), end: end.toUtc());
}

Future<DayActivity> loadDayActivity(
  AppDatabase db,
  String? meId,
  String day,
) async {
  final range = _localRange(day);
  if (range == null) return const DayActivity(entries: 0, points: []);
  final obs =
      await (db.select(db.observations)..where(
            (o) =>
                o.deletedAt.isNull() &
                o.observedAt.isBiggerOrEqualValue(range.start) &
                o.observedAt.isSmallerThanValue(range.end) &
                (meId == null
                    ? const Constant(true)
                    : o.authorId.isNull() | o.authorId.equals(meId)),
          ))
          .get();
  final visits =
      await (db.select(db.nestVisits)..where(
            (v) =>
                v.deletedAt.isNull() &
                v.visitedAt.isBiggerOrEqualValue(range.start) &
                v.visitedAt.isSmallerThanValue(range.end) &
                (meId == null
                    ? const Constant(true)
                    : v.authorId.isNull() | v.authorId.equals(meId)),
          ))
          .get();
  final points = <FieldPoint>[
    for (final o in obs) FieldPoint(at: o.observedAt, lat: o.lat, lon: o.lon),
  ];
  var entries = obs.length;
  for (final v in visits) {
    final nest = await (db.select(db.nests)
          ..where((n) => n.id.equals(v.nestId) & n.deletedAt.isNull()))
        .getSingleOrNull();
    if (nest != null) {
      entries++;
      points.add(FieldPoint(at: v.visitedAt, lat: nest.lat, lon: nest.lon));
      continue;
    }
    final cached = await (db.select(db.publicNestsCache)
          ..where((n) => n.id.equals(v.nestId)))
        .getSingleOrNull();
    entries++;
    if (cached == null) continue;
    final json = jsonDecode(cached.json) as Map<String, dynamic>;
    final lat = (json['lat'] as num?)?.toDouble();
    final lon = (json['lon'] as num?)?.toDouble();
    if (lat != null && lon != null) {
      points.add(FieldPoint(at: v.visitedAt, lat: lat, lon: lon));
    }
  }
  return DayActivity(entries: entries, points: points);
}

({double lat, double lon})? homeOf(Me? user) {
  final h = user?.homeCommune;
  return h == null ? null : (lat: h.lat, lon: h.lon);
}

final dayActivityProvider = StreamProvider.autoDispose
    .family<DayActivity, String>((ref, day) {
      final db = ref.watch(appDatabaseProvider);
      final meId = ref.watch(currentUserProvider.select((u) => u?.id));
      return db
          .customSelect(
            'SELECT 1',
            readsFrom: {
              db.observations,
              db.nestVisits,
              db.nests,
              db.publicNestsCache,
            },
          )
          .watch()
          .asyncMap((_) => loadDayActivity(db, meId, day));
    });

final liveFieldDaysProvider = StreamProvider.autoDispose<List<FieldDay>>((ref) {
  final meId = ref.watch(currentUserProvider.select((u) => u?.id));
  return ref.watch(fieldDaysDaoProvider).watchLive().map(
        (rows) => [
          for (final r in rows)
            if (r.authorId == null || r.authorId == meId) r,
        ],
      );
});

final fieldDayByIdProvider =
    StreamProvider.autoDispose.family<FieldDay?, String>(
      (ref, id) => ref.watch(fieldDaysDaoProvider).watchById(id),
    );

final cardDismissedProvider = StreamProvider.autoDispose<String?>(
  (ref) => ref.watch(kvDaoProvider).watchPref(prefFieldDayCardDismissed),
);

Future<void> dismissFieldDayCard(WidgetRef ref, String day) =>
    ref.read(kvDaoProvider).setPref(prefFieldDayCardDismissed, day);

@immutable
class FieldDayCardState {
  const FieldDayCardState({
    required this.day,
    required this.entries,
    required this.estimate,
  });

  final String day;
  final int entries;
  final FieldDayEstimate? estimate;
}

final fieldDayCardProvider = Provider.autoDispose
    .family<FieldDayCardState?, String>((ref, day) {
  final days = ref.watch(liveFieldDaysProvider).value;
  final dismissed = ref.watch(cardDismissedProvider).value;
  final activity = ref.watch(dayActivityProvider(day)).value;
  final user = ref.watch(currentUserProvider);
  if (days == null || activity == null || activity.entries == 0) return null;
  if (dismissed == day || days.any((d) => d.day == day)) return null;
  return FieldDayCardState(
    day: day,
    entries: activity.entries,
    estimate: estimateFieldDay(activity.points, day, home: homeOf(user)),
  );
});

@immutable
class SeasonTotals {
  const SeasonTotals({
    required this.year,
    required this.days,
    required this.km,
    required this.minutes,
  });

  final int year;
  final int days;
  final int km;
  final int minutes;
}

List<SeasonTotals> seasonTotals(Iterable<FieldDay> rows) {
  final byYear = <int, List<FieldDay>>{};
  for (final r in rows) {
    final year = int.tryParse(r.day.split('-').first);
    if (year != null) (byYear[year] ??= []).add(r);
  }
  final years = byYear.keys.toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final y in years)
      SeasonTotals(
        year: y,
        days: byYear[y]!.length,
        km: byYear[y]!.fold(0, (s, r) => s + r.countedKm),
        minutes: byYear[y]!.fold(0, (s, r) => s + (r.durationMin ?? 0)),
      ),
  ];
}

class SectorOption {
  const SectorOption(this.id, this.name);

  final String id;
  final String name;
}

final sectorOptionsProvider = FutureProvider.autoDispose<List<SectorOption>>((
  ref,
) async {
  final entry = await ref
      .read(kvDaoProvider)
      .referenceCacheEntry(sectorsCacheKey);
  if (entry == null) return const [];
  final json = jsonDecode(entry.json) as Map<String, dynamic>;
  final options = [
    for (final f in (json['features'] as List<dynamic>? ?? const []))
      if ((f as Map<String, dynamic>)['id'] != null)
        SectorOption(
          f['id'].toString(),
          (f['properties'] as Map<String, dynamic>?)?['name'] as String? ?? '',
        ),
  ]..sort((a, b) => a.name.compareTo(b.name));
  return options;
});
