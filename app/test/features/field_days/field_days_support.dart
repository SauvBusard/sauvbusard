import 'package:drift/drift.dart' show Value;
import 'package:sauvbusard/core/api/models.dart';
import 'package:sauvbusard/core/auth/session.dart';
import 'package:sauvbusard/core/db/database.dart';

import '../../support/test_app.dart';

Future<({int status, Object? body})> offlineHandler(dynamic _) async =>
    (status: 503, body: {'code': 'internal', 'status': 503});

const toulHome = HomeCommune(insee: '54528', name: 'Toul', lat: 48.675, lon: 5.892);

SessionSignedIn sessionWithHome([HomeCommune? home = toulHome]) =>
    SessionSignedIn(testUser.copyWith(homeCommune: home));

final fieldNow = DateTime.utc(2026, 6, 15, 8);

Future<void> addObservation(
  AppDatabase db,
  String id,
  DateTime observedAt, {
  double lat = 48.68,
  double lon = 5.89,
}) {
  return db.observationsDao.saveLocal(
    ObservationsCompanion(
      id: Value(id),
      authorId: Value(testUser.id),
      createdAt: Value(observedAt.toUtc()),
      updatedAt: Value(observedAt.toUtc()),
      observedAt: Value(observedAt.toUtc()),
      lat: Value(lat),
      lon: Value(lon),
      locationSource: const Value('gps'),
      species: const Value('pygargus'),
      sex: const Value('male'),
      breedingIndex: const Value(2),
      tagStatus: const Value('undefined'),
      melanistic: const Value(false),
      count: const Value(1),
      notes: const Value(''),
    ),
    now: observedAt.toUtc(),
  );
}

Future<void> addDay(
  AppDatabase db,
  String id,
  String day, {
  int km = 50,
  int? minutes,
  String mode = 'car',
  String? syncError,
}) {
  return db.fieldDaysDao.upsertFromServer(
    FieldDaysCompanion(
      id: Value(id),
      authorId: Value(testUser.id),
      authorPseudonym: const Value('obs_alice'),
      day: Value(day),
      km: Value(km),
      durationMin: Value(minutes),
      mode: Value(mode),
      notes: const Value(''),
      countedKm: Value(mode == 'carpool_passenger' ? 0 : km),
      createdAt: Value(fieldNow),
      updatedAt: Value(fieldNow),
      syncError: Value(syncError),
    ),
  );
}
