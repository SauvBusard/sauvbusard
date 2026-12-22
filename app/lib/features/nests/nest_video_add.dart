import 'dart:io';

import 'package:busard_media/busard_media.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/sync/sync_engine.dart';
import '../capture/media/capture_media.dart';

class NestVideoPreparing extends Notifier<Map<String, double>> {
  @override
  Map<String, double> build() => const {};

  void set(String nestId, double? value) {
    final next = {...state};
    if (value == null) {
      next.remove(nestId);
    } else {
      next[nestId] = value;
    }
    state = Map.unmodifiable(next);
  }
}

final nestVideoPreparingProvider =
    NotifierProvider<NestVideoPreparing, Map<String, double>>(
      NestVideoPreparing.new,
    );

class NestVideoAdder {
  NestVideoAdder(this._ref);

  final Ref _ref;

  Future<VideoProbe> probe(String path) =>
      _ref.read(captureVideoPipelineProvider).probe(path);

  Future<void> add(
    String nestId,
    String sourcePath, {
    int startMs = 0,
    VideoProbe? probe,
  }) async {
    final pipeline = _ref.read(captureVideoPipelineProvider);
    final preparing = _ref.read(nestVideoPreparingProvider.notifier);
    final id = const Uuid().v7();
    preparing.set(nestId, 0);
    String? output;
    try {
      final directory = await _ref.read(captureVideoDirectoryProvider);
      output = '${directory.path}/$id.mp4';
      final prepared = await pipeline.prepare(
        source: sourcePath,
        outputPath: output,
        startMs: startMs,
        probe: probe,
        onProgress: (v) => preparing.set(nestId, v.clamp(0.0, 1.0)),
      );
      final digest = await sha256.bind(File(prepared.video.path).openRead()).first;
      final db = _ref.read(appDatabaseProvider);
      await db
          .into(db.videosLocal)
          .insert(
            VideosLocalCompanion.insert(
              id: id,
              nestId: Value(nestId),
              path: Value(prepared.video.path),
              bytes: Value(prepared.video.bytes),
              sha256: Value(digest.toString()),
              durationMs: Value(prepared.video.durationMs),
              width: Value(prepared.video.width),
              height: Value(prepared.video.height),
              poster: Value(prepared.poster),
              posterThumb: Value(prepared.posterThumb),
              createdAt: _ref.read(clockProvider).now().toUtc(),
            ),
          );
      await _ref.read(syncEngineProvider).syncNow();
    } catch (_) {
      if (output != null) {
        try {
          await File(output).delete();
        } on FileSystemException {
          return;
        }
      }
      rethrow;
    } finally {
      preparing.set(nestId, null);
    }
  }
}

final nestVideoAdderProvider = Provider<NestVideoAdder>(NestVideoAdder.new);
