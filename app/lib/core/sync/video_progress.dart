import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'video_upload.dart';

class VideoUploadProgressNotifier
    extends Notifier<Map<String, VideoUploadProgress>> {
  @override
  Map<String, VideoUploadProgress> build() => const {};

  void update(String id, VideoUploadProgress? progress) {
    final next = {...state};
    if (progress == null) {
      next.remove(id);
    } else {
      next[id] = progress;
    }
    state = Map.unmodifiable(next);
  }
}

final videoUploadProgressProvider =
    NotifierProvider<
      VideoUploadProgressNotifier,
      Map<String, VideoUploadProgress>
    >(VideoUploadProgressNotifier.new);
