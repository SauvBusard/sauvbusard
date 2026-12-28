import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart' show Options, ResponseType;
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/sync/media_repository.dart';
import 'observation_view.dart';

enum VoteFailure { offline, own, limit, generic }

enum LoadFailure { notFound, offline, generic }

@immutable
class ObservationDetailState {
  const ObservationDetailState({
    this.view,
    this.loading = true,
    this.duplicateIds = const [],
    this.voteCounted = true,
    this.voteFailure,
    this.voting = false,
    this.votingValue,
    this.loadFailure,
  });

  final ObservationView? view;
  final bool loading;
  final List<String> duplicateIds;
  final bool voteCounted;
  final VoteFailure? voteFailure;
  final bool voting;
  final int? votingValue;
  final LoadFailure? loadFailure;

  ObservationDetailState copyWith({
    Object? view = _keep,
    bool? loading,
    List<String>? duplicateIds,
    bool? voteCounted,
    Object? voteFailure = _keep,
    bool? voting,
    Object? votingValue = _keep,
    Object? loadFailure = _keep,
  }) {
    return ObservationDetailState(
      view: identical(view, _keep) ? this.view : view as ObservationView?,
      loading: loading ?? this.loading,
      duplicateIds: duplicateIds ?? this.duplicateIds,
      voteCounted: voteCounted ?? this.voteCounted,
      voteFailure: identical(voteFailure, _keep)
          ? this.voteFailure
          : voteFailure as VoteFailure?,
      voting: voting ?? this.voting,
      votingValue: identical(votingValue, _keep)
          ? this.votingValue
          : votingValue as int?,
      loadFailure: identical(loadFailure, _keep)
          ? this.loadFailure
          : loadFailure as LoadFailure?,
    );
  }

  static const _keep = Object();
}

class ObservationDetailController extends Notifier<ObservationDetailState> {
  ObservationDetailController(this.id);

  final String id;
  StreamSubscription<Observation?>? _rowSub;
  StreamSubscription<List<PhotosLocalData>>? _photoSub;
  StreamSubscription<List<VideosLocalData>>? _videoSub;
  bool _hasLocal = false;

  @override
  ObservationDetailState build() {
    final dao = ref.read(observationsDaoProvider);
    _rowSub = dao.watchById(id).listen((_) => _refreshLocal());
    final media = ref.read(mediaRepositoryProvider);
    _photoSub = media
        .watchPhotos(observationId: id)
        .listen((_) => _refreshLocal());
    _videoSub = media
        .watchVideos(observationId: id)
        .listen((_) => _refreshLocal());
    ref.onDispose(() {
      _rowSub?.cancel();
      _photoSub?.cancel();
      _videoSub?.cancel();
    });
    Future<void>.microtask(_init);
    return const ObservationDetailState();
  }

  Future<void> _init() async {
    await _refreshLocal();
    if (!ref.mounted) return;
    if (!_hasLocal) await _loadCache();
    if (!ref.mounted) return;
    await _fetchRemote();
    if (!ref.mounted) return;
    state = state.copyWith(loading: false);
  }

  Future<void> _refreshLocal() async {
    final dao = ref.read(observationsDaoProvider);
    final row = await dao.byId(id);
    if (!ref.mounted) return;
    if (row == null || row.deletedAt != null) {
      _hasLocal = false;
      if (row != null) state = state.copyWith(view: null);
      return;
    }
    _hasLocal = true;
    final photos = await dao.photos(id);
    final videos = await dao.videos(id);
    if (!ref.mounted) return;
    final current = {for (final v in videos) v.id};
    _removedVideos
      ..removeAll(current)
      ..addAll(_seenVideos.difference(current));
    _seenVideos
      ..clear()
      ..addAll(current);
    state = state.copyWith(
      view: _withExtras(ObservationView.fromLocal(row, photos, videos)),
    );
  }

  Future<void> _loadCache() async {
    final db = ref.read(appDatabaseProvider);
    final cached = await (db.select(
      db.publicObservationsCache,
    )..where((c) => c.id.equals(id))).getSingleOrNull();
    if (cached == null || !ref.mounted) return;
    try {
      final view = ObservationView.fromJson(
        jsonDecode(cached.json) as Map<String, dynamic>,
      );
      if (!_hasLocal) state = state.copyWith(view: view);
    } catch (_) {
      return;
    }
  }

  Future<void> _fetchRemote() async {
    try {
      final json = await ref
          .read(apiClientProvider)
          .get('/observations/$id', (d) => d as Map<String, dynamic>);
      if (!ref.mounted) return;
      final duplicates = [
        for (final d
            in (json['possible_duplicate_ids'] as List<dynamic>? ?? const []))
          d as String,
      ];
      if (!_hasLocal) {
        state = state.copyWith(
          view: ObservationView.fromJson(json),
          duplicateIds: duplicates,
        );
        await _storeCache(json);
      } else {
        _remoteExtras = ObservationView.fromJson(json);
        state = state.copyWith(
          view: _withExtras(state.view),
          duplicateIds: duplicates,
        );
      }
    } on ApiException catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        loadFailure: e.status == 404
            ? LoadFailure.notFound
            : e.isNetwork
            ? LoadFailure.offline
            : LoadFailure.generic,
      );
    }
  }

  ObservationView? _remoteExtras;
  final _removedVideos = <String>{};
  final _seenVideos = <String>{};

  ObservationView? _withExtras(ObservationView? local) {
    final extras = _remoteExtras;
    if (local == null || extras == null) return local;
    final review = {for (final p in extras.photos) p.id: p.underReview};
    final videoReview = {for (final v in extras.videos) v.id: v.underReview};
    final known = {for (final v in local.videos) v.id};
    return local.copyWith(
      underReview: extras.underReview,
      videos: [
        for (final v in local.videos) v.withReview(videoReview[v.id] ?? false),
        for (final v in extras.videos)
          if (!known.contains(v.id) && !_removedVideos.contains(v.id)) v,
      ],
      photos: [
        for (final p in local.photos) p.withReview(review[p.id] ?? false),
      ],
    );
  }

  Future<void> _storeCache(Map<String, dynamic> json) async {
    final db = ref.read(appDatabaseProvider);
    await db
        .into(db.publicObservationsCache)
        .insertOnConflictUpdate(
          PublicObservationsCacheCompanion(
            id: Value(id),
            json: Value(jsonEncode(json)),
            fetchedAt: Value(ref.read(clockProvider).now().toUtc()),
          ),
        );
  }

  Future<bool> vote(int value) async {
    final view = state.view;
    final me = ref.read(currentUserProvider);
    if (view == null || state.voting || view.isOwnedBy(me?.id)) return false;
    state = state.copyWith(voting: true, votingValue: value, voteFailure: null);
    final api = ref.read(apiClientProvider);
    try {
      final remove = view.myVote == value;
      final summary = remove
          ? await api.delete(
              '/observations/$id/vote',
              (d) => d as Map<String, dynamic>,
            )
          : await api.put(
              '/observations/$id/vote',
              (d) => d as Map<String, dynamic>,
              body: {'value': value},
            );
      final updated = view.copyWith(
        votesUp: (summary['votes_up'] as num).toInt(),
        votesDown: (summary['votes_down'] as num).toInt(),
        score: (summary['score'] as num).toDouble(),
        myVote: (summary['my_vote'] as num?)?.toInt(),
      );
      state = state.copyWith(
        view: updated,
        voteCounted: summary['counted'] as bool? ?? true,
        voting: false,
        votingValue: null,
      );
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(
        voting: false,
        votingValue: null,
        voteFailure: e.isNetwork
            ? VoteFailure.offline
            : switch (e.code) {
                'own_observation' => VoteFailure.own,
                'rate_limited' => VoteFailure.limit,
                _ => VoteFailure.generic,
              },
      );
      return false;
    }
  }

  Future<bool> restoreVideo(String videoId) async {
    final ok = await ref.read(mediaRepositoryProvider).restoreVideo(videoId);
    if (ok) {
      _removedVideos.remove(videoId);
      await _refreshLocal();
      await _fetchRemote();
    }
    return ok;
  }

  Future<bool> deleteVideo(String videoId) async {
    final db = ref.read(appDatabaseProvider);
    final isLocal = await (db.select(
      db.videosLocal,
    )..where((v) => v.id.equals(videoId))).getSingleOrNull();
    if (isLocal != null) {
      _removedVideos.add(videoId);
      await ref.read(mediaRepositoryProvider).deleteVideo(videoId);
      await _refreshLocal();
      return true;
    }
    try {
      await ref.read(apiClientProvider).delete('/videos/$videoId', (d) => d);
    } on ApiException {
      return false;
    }
    final view = state.view;
    if (view != null) {
      final remaining = [
        for (final v in view.videos)
          if (v.id != videoId) v,
      ];
      _remoteExtras = _remoteExtras?.copyWith(videos: remaining);
      state = state.copyWith(view: view.copyWith(videos: remaining));
    }
    return true;
  }
}

Future<void> restoreObservation(ProviderContainer ref, String id) async {
  final now = ref.read(clockProvider).now().toUtc();
  await ref.read(observationsDaoProvider).restore(id, now);
}

final observationDetailProvider = NotifierProvider.autoDispose
    .family<ObservationDetailController, ObservationDetailState, String>(
      ObservationDetailController.new,
    );

final photoBytesProvider = FutureProvider.autoDispose.family<Uint8List, String>(
  (ref, url) async {
    final dio = ref.watch(dioProvider);
    final origin = ref.watch(appConfigProvider).origin;
    final response = await dio.get<List<int>>(
      url.startsWith('http') ? url : '$origin$url',
      options: Options(responseType: ResponseType.bytes),
    );
    if (response.statusCode != 200 || response.data == null) {
      throw StateError('photo unavailable');
    }
    return Uint8List.fromList(response.data!);
  },
  retry: (_, _) => null,
);
