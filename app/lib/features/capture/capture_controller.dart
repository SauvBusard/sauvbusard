import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/session.dart';
import '../../core/db/app_prefs.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/location_service.dart';
import '../../core/device/photo_pipeline.dart';
import '../../core/device/providers.dart';
import 'capture_validation.dart';

enum GpsStatus { locating, ready, unavailable }

enum LocationSource { gps, map }

@immutable
class PhotoDraft {
  const PhotoDraft({
    required this.id,
    required this.bytes,
    required this.width,
    required this.height,
    this.blurry = false,
    this.existing = false,
  });

  final String id;
  final Uint8List? bytes;
  final int width;
  final int height;
  final bool blurry;
  final bool existing;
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
    this.saving = false,
    this.nestId,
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
  final bool saving;
  final String? nestId;

  bool get hasLocation => lat != null && lon != null;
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
    bool? saving,
    Object? nestId = _keep,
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
      saving: saving ?? this.saving,
      nestId: identical(nestId, _keep) ? this.nestId : nestId as String?,
    );
  }

  static const _keep = Object();
}

class CaptureFormController extends Notifier<CaptureFormState> {
  CaptureFormController(this.editId);

  final String? editId;

  @override
  CaptureFormState build() {
    final now = ref.read(clockProvider).now();
    Future<void>.microtask(_init);
    return CaptureFormState(id: editId ?? const Uuid().v7(), observedAt: now);
  }

  Future<void> _init() async {
    if (editId != null) {
      await _loadExisting(editId!);
    } else {
      await _loadDefaults();
      await _locate();
    }
  }

  Future<void> _loadDefaults() async {
    final kv = ref.read(kvDaoProvider);
    final remember = (await kv.pref(prefRememberLast)) != 'false';
    var next = state.copyWith(loading: false);
    if (remember) {
      final species = await kv.pref(prefLastSpecies);
      final sex = await kv.pref(prefLastSex);
      final behaviour = int.tryParse(await kv.pref(prefLastBehaviour) ?? '');
      next = next.copyWith(
        species: species,
        sex: sex,
        breedingIndex: behaviour,
      );
    }
    state = next;
  }

  Future<void> _loadExisting(String id) async {
    final dao = ref.read(observationsDaoProvider);
    final row = await dao.byId(id);
    if (row == null) {
      state = state.copyWith(loading: false);
      return;
    }
    final photos = await dao.photos(id);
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
      photos: [
        for (final p in photos)
          PhotoDraft(
            id: p.id,
            bytes: p.data,
            width: p.width,
            height: p.height,
            existing: true,
          ),
      ],
    );
  }

  Future<void> _locate() async {
    state = state.copyWith(gps: GpsStatus.locating);
    final service = ref.read(locationServiceProvider);
    final permission = await service.ensurePermission();
    GeoFix? fix;
    if (permission == LocationPermissionState.granted) {
      fix = await service.current();
    }
    if (state.source == LocationSource.map && state.hasLocation) return;
    if (fix == null) {
      state = state.copyWith(gps: GpsStatus.unavailable);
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
    state = state.copyWith(
      lat: double.parse(lat.toStringAsFixed(5)),
      lon: double.parse(lon.toStringAsFixed(5)),
      source: LocationSource.map,
      accuracyM: null,
    );
  }

  void setObservedAt(DateTime value) =>
      state = state.copyWith(observedAt: value);
  void setSpecies(String value) => state = state.copyWith(species: value);
  void setSex(String value) => state = state.copyWith(sex: value);
  void setBreeding(int value) => state = state.copyWith(breedingIndex: value);
  void setTagStatus(String value) => state = state.copyWith(tagStatus: value);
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

  Future<void> addPhoto(Uint8List processed) async {
    final decoded = await compressForUpload(processed);
    final assessment = await ref
        .read(photoAssistantProvider)
        .assess(decoded.bytes);
    state = state.copyWith(
      photos: [
        ...state.photos,
        PhotoDraft(
          id: const Uuid().v7(),
          bytes: decoded.bytes,
          width: decoded.width,
          height: decoded.height,
          blurry: assessment.blurry,
        ),
      ],
    );
  }

  void removePhoto(int index) {
    final photo = state.photos[index];
    state = state.copyWith(
      photos: [...state.photos]..removeAt(index),
      removedPhotoIds: photo.existing
          ? [...state.removedPhotoIds, photo.id]
          : state.removedPhotoIds,
    );
  }

  List<String> get errors => validateCapture(
    CaptureInput(
      observedAt: state.observedAt,
      now: ref.read(clockProvider).now(),
      countText: state.countText,
      tagStatus: state.tagStatus,
      wingTagCode: state.wingTagCode,
      ringNumber: state.ringNumber,
      notes: state.notes,
    ),
  );

  Future<String?> save() async {
    final s = state;
    if (s.saving || !s.hasLocation || errors.isNotEmpty) return null;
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
            width: Value(p.width),
            height: Value(p.height),
            bytes: Value(p.bytes!.length),
            createdAt: now,
          ),
    ];
    await ref
        .read(observationsDaoProvider)
        .saveLocal(
          row,
          newPhotos: newPhotos,
          removedPhotoIds: s.removedPhotoIds,
          now: now,
        );
    final kv = ref.read(kvDaoProvider);
    if ((await kv.pref(prefRememberLast)) != 'false') {
      await kv.setPref(prefLastSpecies, s.species);
      await kv.setPref(prefLastSex, s.sex);
      await kv.setPref(prefLastBehaviour, '${s.breedingIndex}');
    }
    state = state.copyWith(saving: false);
    return s.id;
  }
}

final captureFormProvider = NotifierProvider.autoDispose
    .family<CaptureFormController, CaptureFormState, String?>(
      CaptureFormController.new,
    );
