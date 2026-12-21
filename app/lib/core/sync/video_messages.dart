import '../../i18n/strings.g.dart';

String videoRefusalReason(String? code) {
  final r = t.sync.video_reason;
  return switch (code) {
    'validation' => r.validation,
    'media_unsupported_format' => r.media_unsupported_format,
    'media_dimensions_exceeded' => r.media_dimensions_exceeded,
    'media_orientation_not_applied' => r.media_orientation_not_applied,
    'media_thumbnail_mismatch' => r.media_thumbnail_mismatch,
    'media_too_large' || 'payload_too_large' => r.media_too_large,
    'video_codec_unsupported' => r.video_codec_unsupported,
    'video_extra_tracks' => r.video_extra_tracks,
    'video_too_long' => r.video_too_long,
    'video_too_short' => r.video_too_short,
    'video_frame_rate_exceeded' => r.video_frame_rate_exceeded,
    'video_bitrate_exceeded' => r.video_bitrate_exceeded,
    'upload_checksum_mismatch' => r.upload_checksum_mismatch,
    'media_limit_reached' => r.media_limit_reached,
    'video_quota_exceeded' => r.video_quota_exceeded,
    'storage_full' => r.storage_full,
    'file_missing' => r.file_missing,
    'forbidden' => r.forbidden,
    'not_found' => r.not_found,
    _ => r.other,
  };
}

String videoRefusalMessage(String? code) =>
    t.sync.video_refused(reason: videoRefusalReason(code));
