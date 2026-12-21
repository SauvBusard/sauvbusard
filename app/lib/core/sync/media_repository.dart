import 'dart:io';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/session.dart';
import '../db/database.dart';
import '../db/db_provider.dart';
import '../device/clock.dart';
import '../device/providers.dart';
import 'sync_engine.dart';
import 'video_upload.dart';

sealed class VideoPlayback {
  const VideoPlayback();
}

class LocalVideoPlayback extends VideoPlayback {
  const LocalVideoPlayback(this.path);

  final String path;
}

class RemoteVideoPlayback extends VideoPlayback {
  const RemoteVideoPlayback(this.url, this.expiresAt);

  final String url;
  final DateTime? expiresAt;
}

class MediaRepository {
  MediaRepository({
    required this.db,
    required this.api,
    required this.clock,
    required this.origin,
    required this.sync,
  });

  final AppDatabase db;
  final ApiClient api;
  final Clock clock;
  final String origin;
  final SyncEngine sync;

  Stream<List<PhotosLocalData>> watchPhotos({
    String? observationId,
    String? nestId,
  }) {
    return (db.select(db.photosLocal)
          ..where(
            (p) =>
                p.deletedAt.isNull() &
                (observationId != null
                    ? p.observationId.equals(observationId)
                    : p.nestId.equals(nestId ?? '')),
          )
          ..orderBy([(p) => OrderingTerm.asc(p.createdAt)]))
        .watch();
  }

  Stream<List<VideosLocalData>> watchVideos({
    String? observationId,
    String? nestId,
  }) {
    return (db.select(db.videosLocal)
          ..where(
            (v) =>
                v.deletedAt.isNull() &
                (observationId != null
                    ? v.observationId.equals(observationId)
                    : v.nestId.equals(nestId ?? '')),
          )
          ..orderBy([(v) => OrderingTerm.asc(v.createdAt)]))
        .watch();
  }

  Future<VideoPlayback> playback(String videoId) async {
    final local = await (db.select(
      db.videosLocal,
    )..where((v) => v.id.equals(videoId))).getSingleOrNull();
    final path = local?.path;
    if (path != null && await File(path).exists()) {
      return LocalVideoPlayback(path);
    }
    final video = await api.getVideo(videoId);
    final url = video.contentUrl;
    if (url == null) throw StateError('video not ready');
    return RemoteVideoPlayback(
      url.startsWith('http') ? url : '$origin$url',
      video.contentUrlExpiresAt,
    );
  }

  Future<void> deletePhoto(String id) async {
    final photo = await (db.select(
      db.photosLocal,
    )..where((p) => p.id.equals(id))).getSingleOrNull();
    if (photo == null) return;
    if (photo.uploadedAt == null) {
      await (db.delete(db.photosLocal)..where((p) => p.id.equals(id))).go();
      return;
    }
    await (db.update(db.photosLocal)..where((p) => p.id.equals(id))).write(
      PhotosLocalCompanion(deletedAt: Value(clock.now().toUtc())),
    );
    await sync.syncNow();
  }

  Future<void> deleteVideo(String id) async {
    final video = await (db.select(
      db.videosLocal,
    )..where((v) => v.id.equals(id))).getSingleOrNull();
    if (video == null) return;
    if (video.readyAt == null) {
      await (db.delete(db.videosLocal)..where((v) => v.id.equals(id))).go();
      await deleteLocalFile(video.path);
      return;
    }
    await (db.update(db.videosLocal)..where((v) => v.id.equals(id))).write(
      VideosLocalCompanion(deletedAt: Value(clock.now().toUtc())),
    );
    await sync.syncNow();
  }
}

final mediaRepositoryProvider = Provider<MediaRepository>(
  (ref) => MediaRepository(
    db: ref.watch(appDatabaseProvider),
    api: ref.watch(apiClientProvider),
    clock: ref.watch(clockProvider),
    origin: ref.watch(appConfigProvider).origin,
    sync: ref.watch(syncEngineProvider),
  ),
);
