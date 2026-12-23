import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:drift/drift.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../api/problem.dart';
import '../db/database.dart';
import '../device/clock.dart';
import 'media_errors.dart';

const videoChunkBytes = 1048576;
const _maxResyncs = 5;

class VideoUploadProgress {
  const VideoUploadProgress({required this.sent, required this.total});

  final int sent;
  final int total;

  double get fraction => total == 0 ? 0 : sent / total;
}

typedef VideoProgressSink = void Function(
  String id,
  VideoUploadProgress? progress,
);

typedef ParentReady = Future<bool> Function(VideosLocalData video);

class VideoUploader {
  VideoUploader({
    required this.api,
    required this.db,
    required this.clock,
    required this.onProgress,
    this.chunkBytes = videoChunkBytes,
  });

  final ApiClient api;
  final AppDatabase db;
  final Clock clock;
  final VideoProgressSink onProgress;
  final int chunkBytes;

  Future<void> run(ParentReady parentReady) async {
    final pending =
        await (db.select(db.videosLocal)
              ..where(
                (v) =>
                    v.readyAt.isNull() &
                    v.deletedAt.isNull() &
                    v.syncError.isNull(),
              )
              ..orderBy([(v) => OrderingTerm.asc(v.createdAt)]))
            .get();
    for (final video in pending) {
      if (!await parentReady(video)) continue;
      await _send(video);
    }
    await _removals();
  }

  Future<void> _removals() async {
    final removals = await (db.select(
      db.videosLocal,
    )..where((v) => v.deletedAt.isNotNull() & v.readyAt.isNotNull())).get();
    for (final video in removals) {
      final current = await (db.select(
        db.videosLocal,
      )..where((v) => v.id.equals(video.id))).getSingleOrNull();
      if (current == null || current.deletedAt == null) continue;
      try {
        await api.deleteVideo(video.id);
      } on ApiException catch (e) {
        if (isTransientMediaError(e)) rethrow;
      }
      final removed = await (db.delete(
        db.videosLocal,
      )..where((v) => v.id.equals(video.id) & v.deletedAt.isNotNull())).go();
      if (removed == 0) {
        await restoreUndoneRemoval(api, TrashType.video, video.id);
      }
    }
  }

  Future<void> _send(VideosLocalData video) async {
    try {
      final file = await _localFile(video);
      if (file == null || video.poster == null || video.posterThumb == null) {
        await _refuse(video, 'file_missing');
        return;
      }
      if (await file.length() != video.bytes ||
          await _digest(file) != video.sha256) {
        await _refuse(video, 'upload_checksum_mismatch');
        return;
      }
      var server = await _create(video);
      var offset = _resumeOffset(video, server);
      var resyncs = 0;
      var restarted = false;
      while (!server.isReady) {
        if (!await _stillWanted(video.id)) {
          await _abandon(video.id);
          return;
        }
        if (offset >= video.bytes) {
          if (++resyncs > _maxResyncs) throw const ApiException.unexpected();
          server = await _create(video);
          offset = _resumeOffset(video, server);
          continue;
        }
        final length = math.min(chunkBytes, video.bytes - offset);
        final Uint8List chunk;
        try {
          chunk = await _read(file, offset, length);
        } on FileSystemException {
          if (await _stillWanted(video.id)) rethrow;
          await _abandon(video.id);
          return;
        }
        if (chunk.length != length) {
          await _refuse(video, 'upload_checksum_mismatch');
          return;
        }
        try {
          server = await api.uploadVideoChunk(
            id: video.id,
            start: offset,
            total: video.bytes,
            bytes: chunk,
          );
          offset = server.isReady ? video.bytes : server.receivedBytes;
        } on ApiException catch (e) {
          if (e.code == 'upload_offset_mismatch') {
            if (++resyncs > _maxResyncs) rethrow;
            offset =
                e.problem?.uploadOffset ?? (await _create(video)).receivedBytes;
          } else if (e.status == 404 && !restarted) {
            restarted = true;
            server = await _create(video);
            offset = server.receivedBytes;
          } else {
            rethrow;
          }
        }
        await _saveOffset(video.id, offset);
        onProgress(
          video.id,
          VideoUploadProgress(sent: offset, total: video.bytes),
        );
      }
      if (!await _stillWanted(video.id)) {
        await _abandon(video.id);
        return;
      }
      await _finish(video, server, file);
    } on ApiException catch (e) {
      if (isTransientMediaError(e, storageFullIsFinal: true)) rethrow;
      await _refuse(video, e.code ?? 'validation');
    }
  }

  Future<bool> _stillWanted(String id) async {
    final row = await (db.select(
      db.videosLocal,
    )..where((v) => v.id.equals(id))).getSingleOrNull();
    return row != null && row.deletedAt == null;
  }

  Future<void> _abandon(String id) async {
    onProgress(id, null);
    try {
      await api.deleteVideo(id);
    } on ApiException catch (e) {
      if (isTransientMediaError(e)) rethrow;
    }
  }

  int _resumeOffset(VideosLocalData video, ApiVideo server) {
    if (server.isReady || server.receivedBytes < video.bytes) {
      return server.receivedBytes;
    }
    return ((video.bytes - 1) ~/ chunkBytes) * chunkBytes;
  }

  Future<File?> _localFile(VideosLocalData video) async {
    final path = video.path;
    if (path == null) return null;
    final file = File(path);
    return await file.exists() ? file : null;
  }

  Future<String> _digest(File file) async =>
      (await sha256.bind(file.openRead()).first).toString();

  Future<Uint8List> _read(File file, int offset, int length) async {
    final handle = await file.open();
    try {
      await handle.setPosition(offset);
      return await handle.read(length);
    } finally {
      await handle.close();
    }
  }

  Future<ApiVideo> _create(VideosLocalData video) {
    return api.createVideoUpload(
      FormData.fromMap({
        'id': video.id,
        if (video.observationId != null) 'observation_id': video.observationId,
        if (video.nestId != null) 'nest_id': video.nestId,
        'bytes': video.bytes,
        'sha256': video.sha256,
        'poster': MultipartFile.fromBytes(
          video.poster!,
          filename: '${video.id}_poster.jpg',
          contentType: DioMediaType('image', 'jpeg'),
        ),
        'poster_thumb': MultipartFile.fromBytes(
          video.posterThumb!,
          filename: '${video.id}_poster_thumb.jpg',
          contentType: DioMediaType('image', 'jpeg'),
        ),
      }),
    );
  }

  Future<void> _saveOffset(String id, int offset) {
    return (db.update(db.videosLocal)..where((v) => v.id.equals(id))).write(
      VideosLocalCompanion(receivedBytes: Value(offset)),
    );
  }

  Future<void> _finish(
    VideosLocalData video,
    ApiVideo server,
    File file,
  ) async {
    await (db.update(
      db.videosLocal,
    )..where((v) => v.id.equals(video.id))).write(
      VideosLocalCompanion(
        readyAt: Value((server.readyAt ?? clock.now()).toUtc()),
        path: const Value(null),
        bytes: Value(server.bytes),
        receivedBytes: Value(server.bytes),
        width: server.width == null
            ? const Value.absent()
            : Value(server.width!),
        height: server.height == null
            ? const Value.absent()
            : Value(server.height!),
        durationMs: server.durationMs == null
            ? const Value.absent()
            : Value(server.durationMs!),
        urlPoster: Value(server.urlPoster),
        urlPosterThumb: Value(server.urlPosterThumb),
        syncError: const Value(null),
      ),
    );
    onProgress(video.id, null);
    await deleteLocalFile(file.path);
  }

  Future<void> _refuse(VideosLocalData video, String code) async {
    await (db.update(
      db.videosLocal,
    )..where((v) => v.id.equals(video.id))).write(
      VideosLocalCompanion(
        syncError: Value(code),
        receivedBytes: const Value(0),
      ),
    );
    onProgress(video.id, null);
  }
}

Future<void> deleteLocalFile(String? path) async {
  if (path == null) return;
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
  } on FileSystemException {
    return;
  }
}
