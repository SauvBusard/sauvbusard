import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../db/database.dart';
import '../db/db_provider.dart';

enum PendingKind { observation, nest, visit, chick, fieldDay, photo, video }

@immutable
class PendingItem {
  const PendingItem({
    required this.kind,
    required this.id,
    this.detail,
    this.error,
  });

  final PendingKind kind;
  final String id;
  final String? detail;
  final String? error;
}

Future<List<PendingItem>> loadPendingItems(AppDatabase db) async {
  final items = <PendingItem>[];
  final queued = <String>{};
  for (final entry in await db.outboxDao.pending()) {
    queued.add(entry.entityId);
    switch (entry.entity) {
      case 'observation':
        final row = await db.observationsDao.byId(entry.entityId);
        items.add(
          PendingItem(
            kind: PendingKind.observation,
            id: entry.entityId,
            detail: row?.species,
            error: row?.syncError,
          ),
        );
      case 'nest':
        final row = await db.nestsDao.nestById(entry.entityId);
        items.add(
          PendingItem(
            kind: PendingKind.nest,
            id: entry.entityId,
            detail: row?.localCode,
            error: row?.syncError,
          ),
        );
      case 'nest_visit':
        items.add(PendingItem(kind: PendingKind.visit, id: entry.entityId));
      case 'nest_chick':
        items.add(PendingItem(kind: PendingKind.chick, id: entry.entityId));
      case 'field_day':
        final row = await db.fieldDaysDao.byId(entry.entityId);
        items.add(
          PendingItem(
            kind: PendingKind.fieldDay,
            id: entry.entityId,
            detail: row?.day,
            error: row?.syncError,
          ),
        );
    }
  }
  bool refused(String? error, DateTime? deletedAt, String id) =>
      error != null && deletedAt == null && !queued.contains(id);
  for (final r in await db.select(db.observations).get()) {
    if (!refused(r.syncError, r.deletedAt, r.id)) continue;
    items.add(
      PendingItem(
        kind: PendingKind.observation,
        id: r.id,
        detail: r.species,
        error: r.syncError,
      ),
    );
  }
  for (final r in await db.select(db.nests).get()) {
    if (!refused(r.syncError, r.deletedAt, r.id)) continue;
    items.add(
      PendingItem(
        kind: PendingKind.nest,
        id: r.id,
        detail: r.localCode,
        error: r.syncError,
      ),
    );
  }
  for (final r in await db.select(db.nestVisits).get()) {
    if (!refused(r.syncError, r.deletedAt, r.id)) continue;
    items.add(
      PendingItem(kind: PendingKind.visit, id: r.id, error: r.syncError),
    );
  }
  for (final r in await db.select(db.nestChicks).get()) {
    if (!refused(r.syncError, r.deletedAt, r.id)) continue;
    items.add(
      PendingItem(kind: PendingKind.chick, id: r.id, error: r.syncError),
    );
  }
  for (final r in await db.select(db.fieldDays).get()) {
    if (!refused(r.syncError, r.deletedAt, r.id)) continue;
    items.add(
      PendingItem(
        kind: PendingKind.fieldDay,
        id: r.id,
        detail: r.day,
        error: r.syncError,
      ),
    );
  }
  final photos = await (db.select(
    db.photosLocal,
  )..where((p) => p.uploadedAt.isNull() & p.deletedAt.isNull())).get();
  for (final p in photos) {
    items.add(PendingItem(kind: PendingKind.photo, id: p.id));
  }
  final videos = await (db.select(
    db.videosLocal,
  )..where((v) => v.readyAt.isNull() & v.deletedAt.isNull())).get();
  for (final v in videos) {
    items.add(
      PendingItem(kind: PendingKind.video, id: v.id, error: v.syncError),
    );
  }
  return items;
}

final pendingItemsProvider = StreamProvider.autoDispose<List<PendingItem>>((
  ref,
) {
  final db = ref.watch(appDatabaseProvider);
  return db
      .customSelect(
        'SELECT 1',
        readsFrom: {
          db.outbox,
          db.photosLocal,
          db.videosLocal,
          db.observations,
          db.nests,
          db.nestVisits,
          db.nestChicks,
          db.fieldDays,
        },
      )
      .watch()
      .asyncMap((_) => loadPendingItems(db));
});
