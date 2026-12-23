import 'package:drift/drift.dart';

import '../../../core/api/models.dart';
import '../../../core/db/database.dart';
import '../../../core/sync/video_upload.dart';

Future<void> forgetTrashedItem(AppDatabase db, TrashItem item) async {
  final id = item.id;
  switch (item.type) {
    case TrashType.observation:
      await _dropMedia(
        db,
        (t) => t.observationId.equals(id),
        (t) => t.observationId.equals(id),
      );
      await (db.delete(
        db.observations,
      )..where((o) => o.id.equals(id) & o.deletedAt.isNotNull())).go();
    case TrashType.nest:
      await _dropMedia(
        db,
        (t) => t.nestId.equals(id),
        (t) => t.nestId.equals(id),
      );
      await (db.delete(db.nestVisits)..where((v) => v.nestId.equals(id))).go();
      await (db.delete(db.nestChicks)..where((c) => c.nestId.equals(id))).go();
      await (db.delete(
        db.nests,
      )..where((n) => n.id.equals(id) & n.deletedAt.isNotNull())).go();
    case TrashType.nestVisit:
      await (db.delete(
        db.nestVisits,
      )..where((v) => v.id.equals(id) & v.deletedAt.isNotNull())).go();
    case TrashType.nestChick:
      await (db.delete(
        db.nestChicks,
      )..where((c) => c.id.equals(id) & c.deletedAt.isNotNull())).go();
    case TrashType.photo:
      await (db.delete(db.photosLocal)..where((p) => p.id.equals(id))).go();
    case TrashType.video:
      await _dropVideos(db, (v) => v.id.equals(id));
    case TrashType.fieldDay:
      await (db.delete(
        db.fieldDays,
      )..where((d) => d.id.equals(id) & d.deletedAt.isNotNull())).go();
  }
}

Future<void> forgetAllTrashed(AppDatabase db) async {
  final pending = {for (final o in await db.outboxDao.pending()) o.entityId};
  await (db.delete(
    db.observations,
  )..where((o) => o.deletedAt.isNotNull() & o.id.isNotIn(pending))).go();
  await (db.delete(
    db.nestVisits,
  )..where((v) => v.deletedAt.isNotNull() & v.id.isNotIn(pending))).go();
  await (db.delete(
    db.nestChicks,
  )..where((c) => c.deletedAt.isNotNull() & c.id.isNotIn(pending))).go();
  await (db.delete(
    db.nests,
  )..where((n) => n.deletedAt.isNotNull() & n.id.isNotIn(pending))).go();
  await (db.delete(
    db.fieldDays,
  )..where((d) => d.deletedAt.isNotNull() & d.id.isNotIn(pending))).go();
  await (db.delete(db.photosLocal)..where((p) => p.deletedAt.isNotNull())).go();
  await _dropVideos(db, (v) => v.deletedAt.isNotNull());
}

Future<void> _dropMedia(
  AppDatabase db,
  Expression<bool> Function($PhotosLocalTable) photos,
  Expression<bool> Function($VideosLocalTable) videos,
) async {
  await (db.delete(db.photosLocal)..where(photos)).go();
  await _dropVideos(db, videos);
}

Future<void> _dropVideos(
  AppDatabase db,
  Expression<bool> Function($VideosLocalTable) filter,
) async {
  final rows = await (db.select(db.videosLocal)..where(filter)).get();
  for (final row in rows) {
    await deleteLocalFile(row.path);
  }
  await (db.delete(db.videosLocal)..where(filter)).go();
}
