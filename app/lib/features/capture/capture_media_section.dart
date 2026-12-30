import 'dart:async';

import 'package:busard_media/busard_media.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/image_intake.dart' show sniffImageFormat;
import '../../core/device/photo_failure.dart';
import '../../core/device/photo_source.dart';
import '../../core/device/providers.dart';
import '../../core/sync/video_progress.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../observations/media_sync.dart';
import '../onboarding/onboarding_controller.dart';
import '../observations/photo_image.dart';
import 'capture_controller.dart';
import 'capture_keys.dart';
import 'media/capture_media.dart';
import 'media/image_intake_text.dart';
import 'media/video_error_text.dart';
import 'video_trim_screen.dart';

class CaptureMediaSection extends ConsumerStatefulWidget {
  const CaptureMediaSection({super.key, required this.editId});

  final String? editId;

  @override
  ConsumerState<CaptureMediaSection> createState() =>
      _CaptureMediaSectionState();
}

class _CaptureMediaSectionState extends ConsumerState<CaptureMediaSection> {
  bool _busyPhoto = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverLost());
  }

  Future<void> _recoverLost() async {
    final source = ref.read(photoSourceProvider);
    if (source is! LostPhotoRecovery) return;
    try {
      final lost = await (source as LostPhotoRecovery).recoverLost();
      if (lost == null || !mounted) return;
      await _handlePicked(lost, PhotoOrigin.camera);
    } on Object catch (e, stack) {
      if (!mounted) return;
      _controller.setPhotoError(
        recordImageFailure(
          ref,
          e,
          origin: PhotoOrigin.camera,
          stage: PhotoStage.pick,
          stack: stack,
        ).encoded,
      );
    }
  }

  CaptureFormController get _controller =>
      ref.read(captureFormProvider(widget.editId).notifier);

  Future<T?> _chooseSource<T>({
    required String cameraLabel,
    required String galleryLabel,
    required IconData cameraIcon,
    required IconData galleryIcon,
    required String cameraKey,
    required String galleryKey,
    required T camera,
    required T gallery,
  }) {
    return showSbSheet<T>(
      context: context,
      builder: (sheet) {
        Widget row(String label, IconData icon, String key, T value) => sbQa(
          key,
          SbListRow(
            title: label,
            leading: Icon(icon),
            onTap: () => Navigator.of(sheet).pop(value),
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row(cameraLabel, cameraIcon, cameraKey, camera),
            row(galleryLabel, galleryIcon, galleryKey, gallery),
          ],
        );
      },
    );
  }

  Future<void> _addPhoto() async {
    final origin = await _chooseSource<PhotoOrigin>(
      cameraLabel: t.capture.photo_camera,
      galleryLabel: t.capture.photo_gallery,
      cameraIcon: Icons.photo_camera_outlined,
      galleryIcon: Icons.photo_library_outlined,
      cameraKey: CaptureKeys.photoSourceCamera,
      galleryKey: CaptureKeys.photoSourceGallery,
      camera: PhotoOrigin.camera,
      gallery: PhotoOrigin.gallery,
    );
    if (origin == null || !mounted) return;
    final PickedPhoto? picked;
    try {
      picked = await ref.read(photoSourceProvider).pick(origin);
    } on Object catch (e, stack) {
      if (!mounted) return;
      _controller.setPhotoError(
        recordImageFailure(
          ref,
          e,
          origin: origin,
          stage: PhotoStage.pick,
          stack: stack,
        ).encoded,
      );
      return;
    }
    if (picked == null || !mounted) return;
    await _handlePicked(picked, origin);
  }

  Future<void> _handlePicked(PickedPhoto picked, PhotoOrigin origin) async {
    _controller.setPhotoError(null);
    setState(() => _busyPhoto = true);
    var stage = PhotoStage.decode;
    try {
      final decoded = await decodePhoto(picked.bytes);
      unawaited(
        ref
            .read(diagnosticJournalProvider)
            .record(
              'image',
              'decode ok fmt=${sniffImageFormat(picked.bytes)} in=${picked.bytes.length} ${decoded.width}x${decoded.height}',
            ),
      );
      if (!mounted) return;
      setState(() => _busyPhoto = false);
      stage = PhotoStage.edit;
      final edited = await context.push<DecodedPhoto>(
        '/photo-editor',
        extra: decoded,
      );
      if (edited == null || !mounted) return;
      setState(() => _busyPhoto = true);
      stage = PhotoStage.encode;
      final encoded = await encodePhoto(edited);
      unawaited(
        ref
            .read(diagnosticJournalProvider)
            .record(
              'image',
              'encode ok ${encoded.width}x${encoded.height} out=${encoded.bytes.length} thumb=${encoded.thumb.length}',
            ),
      );
      if (!mounted) return;
      stage = PhotoStage.save;
      await _controller.addPhoto(encoded);
    } on PhotoTooSmallException {
      if (mounted) _controller.setPhotoError('too_small');
    } catch (e, trace) {
      if (!mounted) return;
      _controller.setPhotoError(
        recordImageFailure(
          ref,
          e,
          origin: origin,
          stage: stage,
          stack: trace,
        ).encoded,
      );
    } finally {
      if (mounted) setState(() => _busyPhoto = false);
    }
  }

  Future<void> _addVideo() async {
    if (ref.read(practiceCaptureProvider)) {
      SbToast.show(context, message: t.tutorial.practice.no_video);
      return;
    }
    final origin = await _chooseSource<VideoOrigin>(
      cameraLabel: t.capture.video_camera,
      galleryLabel: t.capture.video_gallery,
      cameraIcon: Icons.videocam_outlined,
      galleryIcon: Icons.video_library_outlined,
      cameraKey: CaptureKeys.videoSourceCamera,
      galleryKey: CaptureKeys.videoSourceGallery,
      camera: VideoOrigin.camera,
      gallery: VideoOrigin.gallery,
    );
    if (origin == null || !mounted) return;
    final picked = await ref.read(captureVideoSourceProvider).pick(origin);
    if (picked == null || !mounted) return;
    _controller.clearVideoError();
    try {
      final probe = await _controller.probeVideo(picked.path);
      if (!mounted) return;
      var start = 0;
      final limit =
          mediaSpec.videoMaxDurationMs + MediaSpec.durationToleranceMs;
      if (probe.durationMs > limit) {
        final chosen = await context.push<int>(
          '/video-trim',
          extra: VideoTrimArgs(path: picked.path, durationMs: probe.durationMs),
        );
        if (chosen == null || !mounted) return;
        start = chosen;
      }
      await _controller.prepareVideo(picked.path, startMs: start, probe: probe);
    } on VideoException catch (e) {
      if (mounted) _controller.setVideoError(e.code.name);
    } catch (_) {
      if (mounted) _controller.setVideoError(VideoErrorCode.encoderFailed.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = captureFormProvider(widget.editId);
    final photos = ref.watch(provider.select((s) => s.photos));
    final video = ref.watch(provider.select((s) => s.video));
    final progress = ref.watch(provider.select((s) => s.videoProgress));
    final videoError = ref.watch(provider.select((s) => s.videoError));
    final photoError = ref.watch(provider.select((s) => s.photoError));
    final upload = ref.watch(
      videoUploadProgressProvider.select((m) => m[video?.id]),
    );
    final sb = context.sb;
    final c = sb.colors;

    final items = <SbMediaItem>[
      for (var i = 0; i < photos.length; i++)
        SbMediaItem(
          kind: SbMediaKind.photo,
          semanticLabel: t.capture.photo_semantic(
            index: i + 1,
            total: photos.length,
          ),
          thumbnail: _PhotoThumb(photo: photos[i], index: i),
        ),
      if (_busyPhoto) const SbMediaItem(kind: SbMediaKind.photo, progress: 0.3),
      if (progress != null)
        SbMediaItem(
          kind: SbMediaKind.video,
          progress: progress,
          semanticLabel: t.capture.video_preparing(
            percent: (progress * 100).round(),
          ),
          thumbnail: sbQa(CaptureKeys.videoProgress, const SizedBox.expand()),
        )
      else if (video != null)
        SbMediaItem(
          kind: SbMediaKind.video,
          duration: SbFormat.duration((video.durationMs / 1000).round()),
          semanticLabel: t.capture.video_semantic(
            duration: SbFormat.duration((video.durationMs / 1000).round()),
          ),
          progress: upload?.fraction,
          failed: video.syncError != null,
          thumbnail: video.posterThumb != null
              ? Image.memory(
                  video.posterThumb!,
                  fit: BoxFit.cover,
                  cacheWidth: 192,
                  gaplessPlayback: true,
                )
              : video.urlPosterThumb != null
              ? UrlImage(url: video.urlPosterThumb)
              : null,
        ),
    ];
    final videoCount = video != null || progress != null ? 1 : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbMediaStrip(
          items: items,
          onAddPhoto: _addPhoto,
          onAddVideo: _addVideo,
          onRemove: (i) {
            if (i < photos.length) {
              _controller.removePhoto(i);
            } else if (videoCount == 1 &&
                i == photos.length + (_busyPhoto ? 1 : 0)) {
              _controller.removeVideo();
            }
          },
          photoLabel: t.capture.photo_add,
          videoLabel: t.capture.video_add,
          removeLabel: t.capture.photo_remove,
          counts: kIsWeb
              ? t.capture.media_counts_photos(
                  photos: photos.length,
                  maxPhotos: maxPhotosPerObservation,
                )
              : t.capture.media_counts(
                  photos: photos.length,
                  maxPhotos: maxPhotosPerObservation,
                  videos: videoCount,
                  maxVideos: maxVideosPerObservation,
                ),
          photoLimitLabel: t.capture.photo_limit(max: maxPhotosPerObservation),
          videoLimitLabel: t.capture.video_limit,
          photoLimitReached: photos.length >= maxPhotosPerObservation,
          videoLimitReached: videoCount >= maxVideosPerObservation,
          showVideo: !kIsWeb,
          photoAddQaKey: CaptureKeys.photoAdd,
          videoAddQaKey: CaptureKeys.videoAdd,
          photoLimitQaKey: CaptureKeys.photoLimit,
          videoLimitQaKey: CaptureKeys.videoLimit,
          thumbQaKey: (i) => i < photos.length
              ? CaptureKeys.photoThumb(i)
              : _busyPhoto && i == photos.length
              ? CaptureKeys.photoBusy
              : CaptureKeys.videoThumb,
          removeQaKey: (i) => i < photos.length
              ? CaptureKeys.photoRemove(i)
              : _busyPhoto && i == photos.length
              ? CaptureKeys.photoBusyRemove
              : CaptureKeys.videoRemove,
        ),
        if (photos.any((p) => p.blurry))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.capture.photo_blurry,
              style: sb.text.bodySmall.copyWith(color: c.warning),
            ),
          ),
        if (video != null && video.existing)
          VideoSyncLine(
            videoId: video.id,
            sent: video.sent,
            syncError: video.syncError,
            qaKey: CaptureKeys.videoSync,
            removeQaKey: CaptureKeys.videoSyncRemove,
            onRemove: _controller.removeVideo,
          ),
        if (!kIsWeb)
          sbQa(
            CaptureKeys.videoPrivacyHint,
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                t.capture.video_privacy_hint,
                style: sb.text.caption.copyWith(color: c.inkMuted),
              ),
            ),
          ),
        if (photoError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SbNotice(
              message: photoError == 'too_small'
                  ? t.capture.photo_too_small
                  : photoErrorText(
                          photoError,
                          cameraLabel: t.capture.photo_camera,
                          galleryLabel: t.capture.photo_gallery,
                        ) ??
                        '${t.capture.photo_failed}\n${t.imageIntake.code(code: 'unknown')}',
              kind: SbNoticeKind.error,
              icon: Icons.error_outline_rounded,
              qaKey: CaptureKeys.photoError,
              onDismiss: () => _controller.setPhotoError(null),
              dismissLabel: t.ui.notice.dismiss,
            ),
          ),
        if (videoError != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SbNotice(
              message: videoErrorMessage(videoError),
              kind: SbNoticeKind.error,
              icon: Icons.error_outline_rounded,
              qaKey: CaptureKeys.videoError,
              onDismiss: _controller.clearVideoError,
              dismissLabel: t.ui.notice.dismiss,
            ),
          ),
      ],
    );
  }
}

class _PhotoThumb extends StatelessWidget {
  const _PhotoThumb({required this.photo, required this.index});

  final PhotoDraft photo;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    final bytes = photo.thumb ?? photo.bytes;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (bytes != null)
          Image.memory(
            bytes,
            fit: BoxFit.cover,
            cacheWidth: 192,
            gaplessPlayback: true,
          )
        else if (photo.urlThumb != null)
          UrlImage(url: photo.urlThumb)
        else
          Icon(Icons.image_outlined, color: c.inkMuted),
        if (photo.existing && !photo.sent)
          Positioned(
            left: 4,
            bottom: 4,
            child: sbQa(
              CaptureKeys.photoWaiting(index),
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: c.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.cloud_off_rounded,
                  size: 16,
                  color: c.inkMuted,
                  semanticLabel: t.sync.photo_waiting,
                ),
              ),
            ),
          ),
        if (photo.blurry)
          Positioned(
            right: 4,
            bottom: 4,
            child: sbQa(
              CaptureKeys.photoBlur(index),
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: c.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.blur_on_rounded, size: 18, color: c.warning),
              ),
            ),
          ),
      ],
    );
  }
}
