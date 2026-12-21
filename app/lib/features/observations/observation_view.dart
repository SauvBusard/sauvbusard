import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';

@immutable
class PhotoRef {
  const PhotoRef({required this.id, this.bytes, this.urlThumb, this.urlFull});

  final String id;
  final Uint8List? bytes;
  final String? urlThumb;
  final String? urlFull;
}

@immutable
class ObservationView {
  const ObservationView({
    required this.id,
    required this.authorId,
    required this.authorPseudonym,
    required this.observedAt,
    required this.lat,
    required this.lon,
    required this.locationSource,
    required this.gpsAccuracyM,
    required this.species,
    required this.sex,
    required this.breedingIndex,
    required this.tagStatus,
    required this.wingTagCode,
    required this.ringNumber,
    required this.melanistic,
    required this.count,
    required this.notes,
    required this.locationPrecision,
    required this.sensitive,
    required this.votesUp,
    required this.votesDown,
    required this.score,
    required this.myVote,
    required this.photos,
    this.syncError,
    this.local = false,
  });

  factory ObservationView.fromLocal(
    Observation o,
    List<PhotosLocalData> photos,
  ) => ObservationView(
    id: o.id,
    authorId: o.authorId,
    authorPseudonym: o.authorPseudonym,
    observedAt: o.observedAt,
    lat: o.lat,
    lon: o.lon,
    locationSource: o.locationSource,
    gpsAccuracyM: o.gpsAccuracyM,
    species: o.species,
    sex: o.sex,
    breedingIndex: o.breedingIndex,
    tagStatus: o.tagStatus,
    wingTagCode: o.wingTagCode,
    ringNumber: o.ringNumber,
    melanistic: o.melanistic,
    count: o.count,
    notes: o.notes,
    locationPrecision: o.locationPrecision,
    sensitive: o.sensitive || o.breedingIndex >= 3,
    votesUp: o.votesUp,
    votesDown: o.votesDown,
    score: o.score,
    myVote: o.myVote,
    photos: [
      for (final p in photos)
        PhotoRef(
          id: p.id,
          bytes: p.data,
          urlThumb: p.urlThumb,
          urlFull: p.urlFull,
        ),
    ],
    syncError: o.syncError,
    local: true,
  );

  factory ObservationView.fromJson(Map<String, dynamic> json) {
    double? dbl(Object? v) => (v as num?)?.toDouble();
    int intOf(Object? v, int fallback) => (v as num?)?.toInt() ?? fallback;
    final breeding = intOf(json['breeding_index'], 1);
    return ObservationView(
      id: json['id'] as String,
      authorId: json['author_id'] as String?,
      authorPseudonym: json['author_pseudonym'] as String?,
      observedAt: DateTime.parse(json['observed_at'] as String).toUtc(),
      lat: dbl(json['lat'])!,
      lon: dbl(json['lon'])!,
      locationSource: json['location_source'] as String? ?? 'gps',
      gpsAccuracyM: dbl(json['gps_accuracy_m']),
      species: json['species'] as String? ?? 'unknown',
      sex: json['sex'] as String? ?? 'unknown',
      breedingIndex: breeding,
      tagStatus: json['tag_status'] as String? ?? 'undefined',
      wingTagCode: json['wing_tag_code'] as String?,
      ringNumber: json['ring_number'] as String?,
      melanistic: json['melanistic'] as bool? ?? false,
      count: intOf(json['count'], 1),
      notes: json['notes'] as String? ?? '',
      locationPrecision: json['location_precision'] as String? ?? 'exact',
      sensitive: json['sensitive'] as bool? ?? breeding >= 3,
      votesUp: intOf(json['votes_up'], 0),
      votesDown: intOf(json['votes_down'], 0),
      score: dbl(json['score']) ?? 0,
      myVote: (json['my_vote'] as num?)?.toInt(),
      photos: [
        for (final p in (json['photos'] as List<dynamic>? ?? const []))
          PhotoRef(
            id: (p as Map<String, dynamic>)['id'] as String,
            urlThumb: p['url_thumb'] as String?,
            urlFull: p['url_full'] as String?,
          ),
      ],
    );
  }

  final String id;
  final String? authorId;
  final String? authorPseudonym;
  final DateTime observedAt;
  final double lat;
  final double lon;
  final String locationSource;
  final double? gpsAccuracyM;
  final String species;
  final String sex;
  final int breedingIndex;
  final String tagStatus;
  final String? wingTagCode;
  final String? ringNumber;
  final bool melanistic;
  final int count;
  final String notes;
  final String locationPrecision;
  final bool sensitive;
  final int votesUp;
  final int votesDown;
  final double score;
  final int? myVote;
  final List<PhotoRef> photos;
  final String? syncError;
  final bool local;

  bool get exact => locationPrecision == 'exact';

  bool isOwnedBy(String? userId) => userId != null && authorId == userId;

  ObservationView withVotes({
    required int votesUp,
    required int votesDown,
    required double score,
    required int? myVote,
  }) => ObservationView(
    id: id,
    authorId: authorId,
    authorPseudonym: authorPseudonym,
    observedAt: observedAt,
    lat: lat,
    lon: lon,
    locationSource: locationSource,
    gpsAccuracyM: gpsAccuracyM,
    species: species,
    sex: sex,
    breedingIndex: breedingIndex,
    tagStatus: tagStatus,
    wingTagCode: wingTagCode,
    ringNumber: ringNumber,
    melanistic: melanistic,
    count: count,
    notes: notes,
    locationPrecision: locationPrecision,
    sensitive: sensitive,
    votesUp: votesUp,
    votesDown: votesDown,
    score: score,
    myVote: myVote,
    photos: photos,
    syncError: syncError,
    local: local,
  );
}
