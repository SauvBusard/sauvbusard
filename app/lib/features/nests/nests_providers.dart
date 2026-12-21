import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/entity_json.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/daos.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/reference/codes.dart' as codes;
import 'nest_record.dart';

final localNestsProvider = StreamProvider<List<Nest>>(
  (ref) => ref.watch(nestsDaoProvider).watchLiveNests(),
);

final pendingNestIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(outboxDaoProvider).watchPendingIds(OutboxEntity.nest),
);

Future<String?> _previewNationalCode(AppDatabase db, Nest n) async {
  final insee = n.communeInsee;
  final national = codes.speciesNationalCode[n.species];
  if (insee == null || insee.isEmpty || national == null) return null;
  final peers = await (db.select(db.nests)
        ..where(
          (r) =>
              r.seasonYear.equals(n.seasonYear) &
              r.species.equals(n.species) &
              r.communeInsee.equals(insee) &
              r.deletedAt.isNull(),
        )
        ..orderBy([
          (r) => OrderingTerm.asc(r.createdAt),
          (r) => OrderingTerm.asc(r.id),
        ]))
      .get();
  final rank = peers.indexWhere((r) => r.id == n.id);
  final letter = String.fromCharCode(65 + (rank < 0 ? 0 : rank).clamp(0, 25));
  final year = (n.seasonYear % 100).toString().padLeft(2, '0');
  return '$year$national$insee$letter';
}

Future<NestDetailData?> _loadLocal(AppDatabase db, String id) async {
  final nest = await db.nestsDao.nestById(id);
  if (nest == null || nest.deletedAt != null) return null;
  final visits = await (db.select(db.nestVisits)
        ..where((v) => v.nestId.equals(id) & v.deletedAt.isNull())
        ..orderBy([(v) => OrderingTerm.desc(v.visitedAt)]))
      .get();
  final chicks = await (db.select(db.nestChicks)
        ..where((c) => c.nestId.equals(id) & c.deletedAt.isNull())
        ..orderBy([(c) => OrderingTerm.asc(c.createdAt)]))
      .get();
  return NestDetailData(
    nest: NestRecord.fromRow(
      nest,
      nationalCode: nest.nationalCode == null
          ? await _previewNationalCode(db, nest)
          : null,
    ),
    visits: [for (final v in visits) VisitView.fromRow(v)],
    chicks: [for (final c in chicks) ChickView.fromRow(c)],
    history: parseHistory(nest.statusHistory),
    local: true,
  );
}

Map<String, dynamic> _jsonMap(dynamic data) =>
    (data is String ? jsonDecode(data) : data) as Map<String, dynamic>;

Future<NestDetailData?> _loadRemote(Ref ref, String id) async {
  try {
    final json = await ref.read(apiClientProvider).get('/nests/$id', _jsonMap);
    return NestDetailData(
      nest: NestRecord(json),
      visits: [
        for (final v in (json['visits'] as List<dynamic>? ?? const []))
          VisitView.fromJson(v as Map<String, dynamic>),
      ],
      chicks: [
        for (final c in (json['chicks'] as List<dynamic>? ?? const []))
          ChickView.fromJson(c as Map<String, dynamic>),
      ],
      history: parseHistory(json['status_history']),
      local: false,
    );
  } on ApiException catch (e) {
    if (e.status == 404) return null;
    final db = ref.read(appDatabaseProvider);
    final cached = await (db.select(db.publicNestsCache)
          ..where((c) => c.id.equals(id)))
        .getSingleOrNull();
    if (cached == null) return null;
    return NestDetailData(
      nest: NestRecord(jsonDecode(cached.json) as Map<String, dynamic>),
      visits: const [],
      chicks: const [],
      history: const [],
      local: false,
    );
  }
}

final nestDetailProvider = StreamProvider.autoDispose
    .family<NestDetailData?, String>((ref, id) async* {
  final db = ref.watch(appDatabaseProvider);
  final changes = db.customSelect(
    'SELECT 1',
    readsFrom: {db.nests, db.nestVisits, db.nestChicks},
  ).watch();
  NestDetailData? remote;
  var remoteTried = false;
  await for (final _ in changes) {
    final local = await _loadLocal(db, id);
    if (local != null) {
      yield local;
      continue;
    }
    if (!remoteTried) {
      remoteTried = true;
      remote = await _loadRemote(ref, id);
    }
    yield remote;
  }
});

class NestActions {
  NestActions(this._ref);

  final Ref _ref;

  AppDatabase get _db => _ref.read(appDatabaseProvider);
  DateTime get _now => _ref.read(clockProvider).now().toUtc();

  Future<void> ensureLocal(NestDetailData data) async {
    if (data.local) return;
    final id = data.nest.id;
    final remote = await _loadRemote(_ref, id);
    final source = remote ?? data;
    await _db.transaction(() async {
      await _db
          .into(_db.nests)
          .insertOnConflictUpdate(nestFromServer(source.nest.json));
      final json = source.nest.json;
      for (final v in (json['visits'] as List<dynamic>? ?? const [])) {
        await _db
            .into(_db.nestVisits)
            .insertOnConflictUpdate(
              nestVisitFromServer(v as Map<String, dynamic>),
            );
      }
      for (final c in (json['chicks'] as List<dynamic>? ?? const [])) {
        await _db
            .into(_db.nestChicks)
            .insertOnConflictUpdate(
              nestChickFromServer(c as Map<String, dynamic>),
            );
      }
      if (json['status_history'] != null) {
        await (_db.update(_db.nests)..where((n) => n.id.equals(id))).write(
          NestsCompanion(
            statusHistory: Value(jsonEncode(json['status_history'])),
          ),
        );
      }
    });
  }

  Future<void> transition(
    NestDetailData data,
    String target, {
    String? note,
  }) async {
    await ensureLocal(data);
    final row = await _db.nestsDao.nestById(data.nest.id);
    if (row == null) return;
    final now = _now;
    final me = _ref.read(currentUserProvider);
    final history = (jsonDecode(row.statusHistory) as List<dynamic>)
      ..add(
        jsonDecode(
          encodeEvent(
            id: const Uuid().v7(),
            from: row.status,
            to: target,
            at: now,
            actor: me?.pseudonym,
            note: note,
          ),
        ),
      );
    final failure = target == 'failed' || target == 'failed_protected';
    final cause = note?.trim();
    await _db.nestsDao.saveNest(
      row.toCompanion(true).copyWith(
            status: Value(target),
            updatedAt: Value(now),
            statusHistory: Value(jsonEncode(history)),
            failureCause: failure && cause != null && cause.isNotEmpty
                ? Value(cause)
                : null,
            syncError: const Value(null),
          ),
      now: now,
    );
  }

  Future<void> deleteNest(String id) =>
      _db.nestsDao.softDeleteNest(id, _now);

  Future<void> deleteVisit(String id) => _db.nestsDao.softDeleteVisit(id, _now);

  Future<void> deleteChick(String id) => _db.nestsDao.softDeleteChick(id, _now);
}

final nestActionsProvider = Provider<NestActions>(NestActions.new);
