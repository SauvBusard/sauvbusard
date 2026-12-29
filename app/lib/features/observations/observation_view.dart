import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import '../../core/reference/codes.dart' as codes;
import '../../i18n/strings.g.dart';
import '../glossary/glossary_data.dart';

@immutable
class PhotoRef {
  const PhotoRef({
    required this.id,
    this.bytes,
    this.urlThumb,
    this.urlFull,
    this.underReview = false,
    this.sent = true,
  });

  final String id;
  final Uint8List? bytes;
  final String? urlThumb;
  final String? urlFull;
  final bool underReview;
  final bool sent;

  PhotoRef withReview(bool value) => PhotoRef(
    id: id,
    bytes: bytes,
    urlThumb: urlThumb,
    urlFull: urlFull,
    underReview: value,
    sent: sent,
  );
}

@immutable
class VideoRef {
  const VideoRef({
    required this.id,
    required this.durationMs,
    this.urlPosterThumb,
    this.urlPoster,
    this.contentUrl,
    this.uploading = false,
    this.underReview = false,
    this.posterBytes,
    this.syncError,
    this.sent = true,
  });

  factory VideoRef.fromRow(VideosLocalData v) => VideoRef(
    id: v.id,
    durationMs: v.durationMs,
    urlPosterThumb: v.urlPosterThumb,
    urlPoster: v.urlPoster,
    posterBytes: v.poster ?? v.posterThumb,
    syncError: v.syncError,
    sent: v.readyAt != null,
  );

  factory VideoRef.fromJson(Map<String, dynamic> json) => VideoRef(
    id: json['id'] as String,
    durationMs: (json['duration_ms'] as num?)?.toInt() ?? 0,
    urlPosterThumb: json['url_poster_thumb'] as String?,
    urlPoster: json['url_poster'] as String?,
    contentUrl: json['content_url'] as String?,
    uploading: json['status'] == 'uploading',
    underReview: json['under_review'] as bool? ?? false,
  );

  final String id;
  final int durationMs;
  final String? urlPosterThumb;
  final String? urlPoster;
  final String? contentUrl;
  final bool uploading;
  final bool underReview;
  final Uint8List? posterBytes;
  final String? syncError;
  final bool sent;

  VideoRef withReview(bool value) => VideoRef(
    id: id,
    durationMs: durationMs,
    urlPosterThumb: urlPosterThumb,
    urlPoster: urlPoster,
    contentUrl: contentUrl,
    uploading: uploading,
    underReview: value,
    posterBytes: posterBytes,
    syncError: syncError,
    sent: sent,
  );

  int get seconds => (durationMs / 1000).round();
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
    required this.sensitive,
    required this.votesUp,
    required this.votesDown,
    required this.score,
    required this.myVote,
    required this.photos,
    this.videos = const [],
    this.authorHidden = false,
    this.underReview = false,
    this.syncError,
    this.local = false,
  });

  factory ObservationView.fromLocal(
    Observation o,
    List<PhotosLocalData> photos, [
    List<VideosLocalData> videos = const [],
  ]) => ObservationView(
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
    sensitive: o.sensitive || o.breedingIndex >= codes.sensitiveBreedingIndex,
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
          sent: p.uploadedAt != null,
        ),
    ],
    videos: [for (final v in videos) VideoRef.fromRow(v)],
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
      sensitive:
          json['sensitive'] as bool? ??
          breeding >= codes.sensitiveBreedingIndex,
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
            underReview: p['under_review'] as bool? ?? false,
          ),
      ],
      videos: [
        for (final v in (json['videos'] as List<dynamic>? ?? const []))
          VideoRef.fromJson(v as Map<String, dynamic>),
      ],
      authorHidden: json['author_hidden'] as bool? ?? false,
      underReview: json['under_review'] as bool? ?? false,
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
  final bool sensitive;
  final int votesUp;
  final int votesDown;
  final double score;
  final int? myVote;
  final List<PhotoRef> photos;
  final List<VideoRef> videos;
  final bool authorHidden;
  final bool underReview;
  final String? syncError;
  final bool local;

  bool isOwnedBy(String? userId) => userId != null && authorId == userId;

  ObservationView copyWith({
    int? votesUp,
    int? votesDown,
    double? score,
    Object? myVote = _keep,
    List<PhotoRef>? photos,
    List<VideoRef>? videos,
    bool? underReview,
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
    sensitive: sensitive,
    votesUp: votesUp ?? this.votesUp,
    votesDown: votesDown ?? this.votesDown,
    score: score ?? this.score,
    myVote: identical(myVote, _keep) ? this.myVote : myVote as int?,
    photos: photos ?? this.photos,
    videos: videos ?? this.videos,
    authorHidden: authorHidden,
    underReview: underReview ?? this.underReview,
    syncError: syncError,
    local: local,
  );

  static const _keep = Object();
}

String sensitiveLabel(int breedingIndex) =>
    breedingIndex >= codes.sensitiveBreedingIndex
    ? breedingGroupLabel(breedingGroupOf(breedingIndex))
    : t.observations.mine.sensitive;

String votesInWords(int up, int down) => [
  if (up > 0) t.observations.votes_up_words(n: up),
  if (down > 0) t.observations.votes_down_words(n: down),
].join(', ');
