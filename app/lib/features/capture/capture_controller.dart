import 'dart:async';
import 'dart:io';

import 'package:busard_media/busard_media.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show KeepAliveLink;
import 'package:uuid/uuid.dart';

import '../../core/auth/session.dart';
import '../../core/db/app_prefs.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../onboarding/onboarding_controller.dart';
import 'capture_validation.dart';
import 'media/capture_media.dart';

enum GpsStatus { locating, ready, unavailable }

enum LocationSource { gps, map }

@immutable
class PhotoDraft {
  const PhotoDraft({
    required this.id,
    required this.bytes,
    required this.width,
    required this.height,
    this.thumb,
    this.blurry = false,
    this.existing = false,
    this.urlThumb,
    this.sent = false,
  });

  final String id;
  final Uint8List? bytes;
  final Uint8List? thumb;
  final String? urlThumb;
  final bool sent;
  final int width;
  final int height;
  final bool blurry;
  final bool existing;
}

@immutable
class VideoDraft {
  const VideoDraft({
    required this.id,
    required this.durationMs,
    required this.width,
    required this.height,
    required this.posterThumb,
    this.path,
    this.poster,
    this.bytes = 0,
    this.sha256 = '',
    this.existing = false,
    this.urlPosterThumb,
    this.syncError,
    this.sent = false,
  });

  final String id;
  final String? path;
  final int bytes;
  final String sha256;
  final int durationMs;
  final int width;
  final int height;
  final Uint8List? poster;
  final Uint8List? posterThumb;
  final bool existing;
  final String? urlPosterThumb;
  final String? syncError;
  final bool sent;
}

@immutable
class CaptureFormState {
  const CaptureFormState({
    required this.id,
    required this.observedAt,
    this.loading = true,
    this.createdAt,
    this.lat,
    this.lon,
    this.source = LocationSource.gps,
    this.accuracyM,
    this.gps = GpsStatus.locating,
    this.species = 'unknown',
    this.sex = 'unknown',
    this.breedingIndex = 1,
    this.tagStatus = 'undefined',
    this.wingTagCode = '',
    this.ringNumber = '',
    this.melanistic = false,
    this.countText = '1',
    this.notes = '',
    this.photos = const [],
    this.removedPhotoIds = const [],
    this.video,
    this.removedVideoIds = const [],
    this.videoProgress,
    this.videoError,
    this.photoError,
    this.lastSpecies,
    this.lastSex,
    this.lastBreeding,
    this.saving = false,
    this.nestId,
    this.chosen = const {},
  });

  final String id;
  final DateTime observedAt;
  final bool loading;
  final DateTime? createdAt;
  final double? lat;
  final double? lon;
  final LocationSource source;
  final double? accuracyM;
  final GpsStatus gps;
  final String species;
  final String sex;
  final int breedingIndex;
  final String tagStatus;
  final String wingTagCode;
  final String ringNumber;
  final bool melanistic;
  final String countText;
  final String notes;
  final List<PhotoDraft> photos;
  final List<String> removedPhotoIds;
  final VideoDraft? video;
  final List<String> removedVideoIds;
  final double? videoProgress;
  final String? videoError;
  final String? photoError;
  final String? lastSpecies;
  final String? lastSex;
  final int? lastBreeding;
  final bool saving;
  final String? nestId;
  final Set<String> chosen;

  bool get hasLocation => lat != null && lon != null;
  bool get preparingVideo => videoProgress != null;
  bool get canRepeatLast => lastSpecies != null && !isEdit;
  bool get sensitive => breedingIndex >= 3;
  bool get isEdit => createdAt != null;

  CaptureFormState copyWith({
    bool? loading,
    DateTime? observedAt,
    DateTime? createdAt,
    Object? lat = _keep,
    Object? lon = _keep,
    LocationSource? source,
    Object? accuracyM = _keep,
    GpsStatus? gps,
    String? species,
    String? sex,
    int? breedingIndex,
    String? tagStatus,
    String? wingTagCode,
    String? ringNumber,
    bool? melanistic,
    String? countText,
    String? notes,
    List<PhotoDraft>? photos,
    List<String>? removedPhotoIds,
    Object? video = _keep,
    List<String>? removedVideoIds,
    Object? videoProgress = _keep,
    Object? videoError = _keep,
    Object? photoError = _keep,
    Object? lastSpecies = _keep,
    Object? lastSex = _keep,
    Object? lastBreeding = _keep,
    bool? saving,
    Object? nestId = _keep,
    Set<String>? chosen,
  }) {
    return CaptureFormState(
      id: id,
      observedAt: observedAt ?? this.observedAt,
      loading: loading ?? this.loading,
      createdAt: createdAt ?? this.createdAt,
      lat: identical(lat, _keep) ? this.lat : lat as double?,
      lon: identical(lon, _keep) ? this.lon : lon as double?,
      source: source ?? this.source,
      accuracyM: identical(accuracyM, _keep)
          ? this.accuracyM
          : accuracyM as double?,
      gps: gps ?? this.gps,
      species: species ?? this.species,
      sex: sex ?? this.sex,
      breedingIndex: breedingIndex ?? this.breedingIndex,
      tagStatus: tagStatus ?? this.tagStatus,
      wingTagCode: wingTagCode ?? this.wingTagCode,
      ringNumber: ringNumber ?? this.ringNumber,
      melanistic: melanistic ?? this.melanistic,
      countText: countText ?? this.countText,
      notes: notes ?? this.notes,
      photos: photos ?? this.photos,
      removedPhotoIds: removedPhotoIds ?? this.removedPhotoIds,
      video: identical(video, _keep) ? this.video : video as VideoDraft?,
      removedVideoIds: removedVideoIds ?? this.removedVideoIds,
      videoProgress: identical(videoProgress, _keep)
          ? this.videoProgress
          : videoProgress as double?,
      videoError: identical(videoError, _keep)
          ? this.videoError
          : videoError as String?,
      photoError: identical(photoError, _keep)
          ? this.photoError
          : photoError as String?,
      lastSpecies: identical(lastSpecies, _keep)
          ? this.lastSpecies
          : lastSpecies as String?,
      lastSex: identical(lastSex, _keep) ? this.lastSex : lastSex as String?,
      lastBreeding: identical(lastBreeding, _keep)
          ? this.lastBreeding
          : lastBreeding as int?,
      saving: saving ?? this.saving,
      nestId: identical(nestId, _keep) ? this.nestId : nestId as String?,
      chosen: chosen ?? this.chosen,
    );
  }

  static const choiceSpecies = 'species';
  static const choiceSex = 'sex';
  static const choiceBreeding = 'breeding';
  static const choiceTag = 'tag';
  static const allChoices = {
    choiceSpecies,
    choiceSex,
    choiceBreeding,
    choiceTag,
  };

  bool isChosen(String field) => chosen.contains(field);

  static const _keep = Object();
}

class CaptureFormController extends Notifier<CaptureFormState> {
  CaptureFormController(this.editId);

  final String? editId;
  StreamSubscription<GeoFix>? _gpsSubscription;
  late VideoPipeline _pipeline;
  CaptureFormState? _latest;
  CaptureFormState? _baseline;
  KeepAliveLink? _keepAlive;
  bool _suspended = false;
  bool _saved = false;
  bool _disposed = false;

  @override
  CaptureFormState build() {
    ref.watch(currentUserProvider.select((user) => user?.id));
    final now = ref.read(clockProvider).now().toLocal();
    _pipeline = ref.read(captureVideoPipelineProvider);
    _disposed = false;
    _saved = false;
    _latest = null;
    _baseline = null;
    _suspended = false;
    _keepAlive = editId == null && !ref.read(practiceCaptureProvider)
        ? ref.keepAlive()
        : null;
    listenSelf((_, next) => _latest = next);
    ref.onDispose(_dispose);
    Future<void>.microtask(_init);
    return CaptureFormState(id: editId ?? const Uuid().v7(), observedAt: now);
  }

  void _dispose() {
    _disposed = true;
    _gpsSubscription?.cancel();
    final latest = _latest;
    final video = latest?.video;
    if (latest != null && latest.preparingVideo) {
      _pipeline.cancel();
    }
    if (!_saved && video != null && !video.existing && video.path != null) {
      _deleteFile(video.path!);
    }
  }

  Future<void> _init() async {
    if (editId != null) {
      await _loadExisting(editId!);
      _baseline = state;
    } else {
      await _loadDefaults();
      _baseline = state;
      await _locate();
    }
  }

  bool get isDirty {
    final b = _baseline;
    if (b == null) return false;
    final s = state;
    return s.observedAt != b.observedAt ||
        s.species != b.species ||
        s.sex != b.sex ||
        s.breedingIndex != b.breedingIndex ||
        s.tagStatus != b.tagStatus ||
        s.wingTagCode != b.wingTagCode ||
        s.ringNumber != b.ringNumber ||
        s.melanistic != b.melanistic ||
        s.countText != b.countText ||
        s.notes != b.notes ||
        s.photos.length != b.photos.length ||
        s.video?.id != b.video?.id ||
        s.preparingVideo ||
        s.removedPhotoIds.isNotEmpty ||
        s.removedVideoIds.isNotEmpty ||
        (s.source == LocationSource.map && (s.lat != b.lat || s.lon != b.lon));
  }

  void suspendLocation() {
    if (_disposed || _gpsSubscription == null) return;
    _gpsSubscription!.cancel();
    _gpsSubscription = null;
    _suspended = true;
  }

  void resumeLocation() {
    if (_disposed || !_suspended) return;
    _suspended = false;
    if (state.source == LocationSource.gps) _locate();
  }

  void discard() {
    if (editId != null) return;
    ref.invalidateSelf();
  }

  void releaseIfClean() {
    if (editId != null || isDirty) return;
    _keepAlive?.close();
    _keepAlive = null;
  }

  Future<void> _loadDefaults() async {
    final kv = ref.read(kvDaoProvider);
    final remember = (await kv.pref(prefRememberLast)) != 'false';
    var next = state.copyWith(loading: false);
    if (remember) {
      final species = await kv.pref(prefLastSpecies);
      final sex = await kv.pref(prefLastSex);
      final behaviour = int.tryParse(await kv.pref(prefLastBehaviour) ?? '');
      if (species != null) {
        next = next.copyWith(
          species: species,
          lastSpecies: species,
          lastSex: sex ?? 'unknown',
          lastBreeding: behaviour ?? 1,
          chosen: {...next.chosen, CaptureFormState.choiceSpecies},
        );
      }
    }
    if (_disposed) return;
    state = next;
  }

  void applyLastChoices({bool asStart = false}) {
    final species = state.lastSpecies;
    if (species == null) return;
    state = state.copyWith(
      species: species,
      sex: state.lastSex ?? 'unknown',
      breedingIndex: state.lastBreeding ?? 1,
      tagStatus: 'undefined',
      wingTagCode: '',
      ringNumber: '',
      countText: '1',
      chosen: CaptureFormState.allChoices,
    );
    if (asStart) _baseline = state;
  }

  Future<void> _loadExisting(String id) async {
    final dao = ref.read(observationsDaoProvider);
    final row = await dao.byId(id);
    if (row == null) {
      state = state.copyWith(loading: false);
      return;
    }
    final photos = await dao.photos(id);
    final videos = await dao.videos(id);
    if (_disposed) return;
    state = state.copyWith(
      loading: false,
      createdAt: row.createdAt,
      observedAt: row.observedAt.toLocal(),
      lat: row.lat,
      lon: row.lon,
      source: row.locationSource == 'map'
          ? LocationSource.map
          : LocationSource.gps,
      accuracyM: row.gpsAccuracyM,
      gps: GpsStatus.ready,
      species: row.species,
      sex: row.sex,
      breedingIndex: row.breedingIndex,
      tagStatus: row.tagStatus,
      wingTagCode: row.wingTagCode ?? '',
      ringNumber: row.ringNumber ?? '',
      melanistic: row.melanistic,
      countText: '${row.count}',
      notes: row.notes,
      nestId: row.nestId,
      chosen: CaptureFormState.allChoices,
      photos: [
        for (final p in photos)
          PhotoDraft(
            id: p.id,
            bytes: p.data,
            thumb: p.thumb,
            width: p.width,
            height: p.height,
            existing: true,
            urlThumb: p.urlThumb,
            sent: p.uploadedAt != null,
          ),
      ],
      video: videos.isEmpty
          ? null
          : VideoDraft(
              id: videos.first.id,
              path: videos.first.path,
              bytes: videos.first.bytes,
              sha256: videos.first.sha256,
              durationMs: videos.first.durationMs,
              width: videos.first.width,
              height: videos.first.height,
              poster: videos.first.poster,
              posterThumb: videos.first.posterThumb,
              existing: true,
              urlPosterThumb: videos.first.urlPosterThumb,
              syncError: videos.first.syncError,
              sent: videos.first.readyAt != null,
            ),
    );
  }

  Future<void> _locate() async {
    await _gpsSubscription?.cancel();
    _gpsSubscription = null;
    state = state.copyWith(gps: GpsStatus.locating);
    final service = ref.read(locationServiceProvider);
    final permission = await service.ensurePermission();
    GeoFix? fix;
    if (permission == LocationPermissionState.granted) {
      fix = await service.current();
    }
    if (_disposed) return;
    if (state.source == LocationSource.map && state.hasLocation) return;
    if (fix == null) {
      state = state.copyWith(gps: GpsStatus.unavailable);
      return;
    }
    _applyFix(fix);
    _gpsSubscription = service.watch().listen(_applyFix);
  }

  void _applyFix(GeoFix fix) {
    if (_disposed || state.source == LocationSource.map && state.hasLocation) {
      return;
    }
    state = state.copyWith(
      gps: GpsStatus.ready,
      lat: fix.lat,
      lon: fix.lon,
      accuracyM: fix.accuracyM,
      source: LocationSource.gps,
    );
  }

  Future<void> retryGps() async {
    state = state.copyWith(source: LocationSource.gps, lat: null, lon: null);
    await _locate();
  }

  void setMapPoint(double lat, double lon) {
    _gpsSubscription?.cancel();
    _gpsSubscription = null;
    state = state.copyWith(
      lat: double.parse(lat.toStringAsFixed(5)),
      lon: double.parse(lon.toStringAsFixed(5)),
      source: LocationSource.map,
      accuracyM: null,
    );
  }

  void setObservedAt(DateTime value) =>
      state = state.copyWith(observedAt: value);
  void setSpecies(String value) => state = state.copyWith(
    species: value,
    chosen: {...state.chosen, CaptureFormState.choiceSpecies},
  );
  void setSex(String value) => state = state.copyWith(
    sex: value,
    chosen: {...state.chosen, CaptureFormState.choiceSex},
  );
  void setBreeding(int value) => state = state.copyWith(
    breedingIndex: value,
    chosen: {...state.chosen, CaptureFormState.choiceBreeding},
  );
  void setTagStatus(String value) => state = state.copyWith(
    tagStatus: value,
    chosen: {...state.chosen, CaptureFormState.choiceTag},
  );
  void setWingTag(String value) => state = state.copyWith(wingTagCode: value);
  void setRing(String value) => state = state.copyWith(ringNumber: value);
  void setMelanistic(bool value) => state = state.copyWith(melanistic: value);
  void setCountText(String value) => state = state.copyWith(countText: value);
  void setNotes(String value) => state = state.copyWith(notes: value);

  void incrementCount() {
    final current = int.tryParse(state.countText.trim()) ?? 0;
    state = state.copyWith(countText: '${(current + 1).clamp(1, 999)}');
  }

  void decrementCount() {
    final current = int.tryParse(state.countText.trim()) ?? 2;
    state = state.copyWith(countText: '${(current - 1).clamp(1, 999)}');
  }

  bool get canAddPhoto => state.photos.length < maxPhotosPerObservation;

  Future<void> addPhoto(EncodedPhoto photo) async {
    if (!canAddPhoto) return;
    final assessment = await ref
        .read(photoAssistantProvider)
        .assess(photo.bytes);
    if (_disposed) return;
    state = state.copyWith(
      photoError: null,
      photos: [
        ...state.photos,
        PhotoDraft(
          id: const Uuid().v7(),
          bytes: photo.bytes,
          thumb: photo.thumb,
          width: photo.width,
          height: photo.height,
          blurry: assessment.blurry,
        ),
      ],
    );
  }

  void setPhotoError(String? code) => state = state.copyWith(photoError: code);

  void removePhoto(int index) {
    final photo = state.photos[index];
    state = state.copyWith(
      photos: [...state.photos]..removeAt(index),
      removedPhotoIds: photo.existing
          ? [...state.removedPhotoIds, photo.id]
          : state.removedPhotoIds,
    );
  }

  Future<VideoProbe> probeVideo(String path) => _pipeline.probe(path);

  void clearVideoError() => state = state.copyWith(videoError: null);

  void setVideoError(String code) => state = state.copyWith(videoError: code);

  Future<void> prepareVideo(
    String sourcePath, {
    int startMs = 0,
    VideoProbe? probe,
  }) async {
    if (state.video != null || state.preparingVideo) return;
    final pipeline = _pipeline;
    final id = const Uuid().v7();
    state = state.copyWith(videoProgress: 0.0, videoError: null);
    String? output;
    try {
      final directory = await ref.read(captureVideoDirectoryProvider);
      output = '${directory.path}/$id.mp4';
      final prepared = await pipeline.prepare(
        source: sourcePath,
        outputPath: output,
        startMs: startMs,
        probe: probe,
        onProgress: (value) {
          if (!_disposed && state.preparingVideo) {
            state = state.copyWith(videoProgress: value.clamp(0.0, 1.0));
          }
        },
      );
      final digest = await sha256
          .bind(File(prepared.video.path).openRead())
          .first;
      if (_disposed) {
        await _deleteFile(prepared.video.path);
        return;
      }
      state = state.copyWith(
        videoProgress: null,
        video: VideoDraft(
          id: id,
          path: prepared.video.path,
          bytes: prepared.video.bytes,
          sha256: digest.toString(),
          durationMs: prepared.video.durationMs,
          width: prepared.video.width,
          height: prepared.video.height,
          poster: prepared.poster,
          posterThumb: prepared.posterThumb,
        ),
      );
    } on VideoException catch (e) {
      if (output != null) await _deleteFile(output);
      if (_disposed) return;
      state = state.copyWith(
        videoProgress: null,
        videoError: e.code == VideoErrorCode.cancelled ? null : e.code.name,
      );
    } catch (_) {
      if (output != null) await _deleteFile(output);
      if (_disposed) return;
      state = state.copyWith(
        videoProgress: null,
        videoError: VideoErrorCode.encoderFailed.name,
      );
    }
  }

  Future<void> removeVideo() async {
    if (state.preparingVideo) {
      await _pipeline.cancel();
      return;
    }
    final video = state.video;
    if (video == null) return;
    state = state.copyWith(
      video: null,
      removedVideoIds: video.existing
          ? [...state.removedVideoIds, video.id]
          : state.removedVideoIds,
    );
    if (!video.existing && video.path != null) await _deleteFile(video.path!);
  }

  Future<void> _deleteFile(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      return;
    }
  }

  List<CaptureIssue> get issues => validateCaptureFields(
    CaptureInput(
      observedAt: state.observedAt,
      now: ref.read(clockProvider).now().toLocal(),
      countText: state.countText,
      tagStatus: state.tagStatus,
      wingTagCode: state.wingTagCode,
      ringNumber: state.ringNumber,
      notes: state.notes,
    ),
  );

  List<String> get errors => [for (final issue in issues) issue.message];

  Future<String?> save() async {
    final s = state;
    if (ref.read(practiceCaptureProvider) ||
        s.saving ||
        s.preparingVideo ||
        !s.hasLocation ||
        errors.isNotEmpty) {
      return null;
    }
    state = s.copyWith(saving: true);
    final clock = ref.read(clockProvider);
    final now = clock.now().toUtc();
    final user = ref.read(currentUserProvider);
    final isRead = s.tagStatus == 'read';
    String? clean(String value) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final row = ObservationsCompanion(
      id: Value(s.id),
      authorId: s.isEdit ? const Value.absent() : Value(user?.id),
      authorPseudonym: s.isEdit ? const Value.absent() : Value(user?.pseudonym),
      createdAt: Value((s.createdAt ?? now).toUtc()),
      updatedAt: Value(now),
      observedAt: Value(s.observedAt.toUtc()),
      lat: Value(s.lat!),
      lon: Value(s.lon!),
      locationSource: Value(s.source == LocationSource.map ? 'map' : 'gps'),
      gpsAccuracyM: Value(s.source == LocationSource.map ? null : s.accuracyM),
      species: Value(s.species),
      sex: Value(s.sex),
      breedingIndex: Value(s.breedingIndex),
      tagStatus: Value(s.tagStatus),
      wingTagCode: Value(isRead ? clean(s.wingTagCode.toUpperCase()) : null),
      ringNumber: Value(isRead ? clean(s.ringNumber) : null),
      melanistic: Value(s.melanistic),
      count: Value(int.parse(s.countText.trim())),
      notes: Value(s.notes.trim()),
      nestId: Value(s.nestId),
      sensitive: Value(s.sensitive),
      syncError: const Value(null),
    );
    final newPhotos = [
      for (final p in s.photos)
        if (!p.existing && p.bytes != null)
          PhotosLocalCompanion.insert(
            id: p.id,
            observationId: Value(s.id),
            data: Value(p.bytes),
            thumb: Value(p.thumb),
            width: Value(p.width),
            height: Value(p.height),
            bytes: Value(p.bytes!.length),
            createdAt: now,
          ),
    ];
    final video = s.video;
    final newVideos = [
      if (video != null && !video.existing)
        VideosLocalCompanion.insert(
          id: video.id,
          observationId: Value(s.id),
          path: Value(video.path),
          bytes: Value(video.bytes),
          sha256: Value(video.sha256),
          durationMs: Value(video.durationMs),
          width: Value(video.width),
          height: Value(video.height),
          poster: Value(video.poster),
          posterThumb: Value(video.posterThumb),
          createdAt: now,
        ),
    ];
    await ref
        .read(observationsDaoProvider)
        .saveLocal(
          row,
          newPhotos: newPhotos,
          removedPhotoIds: s.removedPhotoIds,
          newVideos: newVideos,
          removedVideoIds: s.removedVideoIds,
          now: now,
        );
    _saved = true;
    _keepAlive?.close();
    _keepAlive = null;
    final kv = ref.read(kvDaoProvider);
    if ((await kv.pref(prefRememberLast)) != 'false') {
      await kv.setPref(prefLastSpecies, s.species);
      await kv.setPref(prefLastSex, s.sex);
      await kv.setPref(prefLastBehaviour, '${s.breedingIndex}');
    }
    if (!_disposed) state = state.copyWith(saving: false);
    return s.id;
  }
}

final captureFormProvider = NotifierProvider.autoDispose
    .family<CaptureFormController, CaptureFormState, String?>(
      CaptureFormController.new,
    );
