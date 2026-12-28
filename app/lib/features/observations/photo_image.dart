import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'observation_detail_controller.dart';
import 'observation_view.dart';
import 'observations_keys.dart';

class PhotoImage extends ConsumerWidget {
  const PhotoImage({
    super.key,
    required this.photo,
    this.full = false,
    this.viewer = false,
    this.fit = BoxFit.cover,
  });

  final PhotoRef photo;
  final bool full;
  final bool viewer;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = photo.bytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        cacheWidth: full ? null : 960,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const _BrokenImage(),
      );
    }
    final url = full
        ? (photo.urlFull ?? photo.urlThumb)
        : (photo.urlThumb ?? photo.urlFull);
    if (viewer && url != null) {
      return _FullPhoto(url: url, thumbUrl: photo.urlThumb, fit: fit);
    }
    return UrlImage(url: url, fit: fit);
  }
}

class _FullPhoto extends ConsumerWidget {
  const _FullPhoto({
    required this.url,
    required this.thumbUrl,
    required this.fit,
  });

  final String url;
  final String? thumbUrl;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.sb.colors;
    final loaded = ref.watch(photoBytesProvider(url));
    void retry() => ref.invalidate(photoBytesProvider(url));
    final data = loaded.value;
    if (data != null) {
      return Image.memory(
        data,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) =>
            _FullPhotoError(offline: false, onRetry: retry),
      );
    }
    final error = loaded.error;
    if (error != null && !loaded.isLoading) {
      return _FullPhotoError(
        offline: error is DioException && error.response == null,
        onRetry: retry,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumbUrl != null && thumbUrl != url)
          UrlImage(url: thumbUrl, fit: fit),
        Center(
          child: Semantics(
            label: t.observations.viewer.loading,
            child: CircularProgressIndicator(strokeWidth: 3, color: c.onMedia),
          ),
        ),
      ],
    );
  }
}

class _FullPhotoError extends StatelessWidget {
  const _FullPhotoError({required this.offline, required this.onRetry});

  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final viewer = t.observations.viewer;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              color: sb.colors.onMedia,
              size: 40,
            ),
            const SizedBox(height: 12),
            Text(
              offline ? viewer.offline : viewer.unavailable,
              textAlign: TextAlign.center,
              style: sb.text.body.copyWith(color: sb.colors.onMedia),
            ),
            const SizedBox(height: 12),
            QaId(
              ObservationsKeys.photoViewerRetry,
              child: SbPressable(
                onTap: onRetry,
                radius: SbRadius.m,
                semanticLabel: viewer.retry,
                excludeChildSemantics: true,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Center(
                      widthFactor: 1,
                      child: Text(
                        viewer.retry,
                        style: sb.text.label.copyWith(
                          color: sb.colors.onMedia,
                          decoration: TextDecoration.underline,
                          decorationColor: sb.colors.onMedia,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class UrlImage extends ConsumerWidget {
  const UrlImage({super.key, required this.url, this.fit = BoxFit.cover});

  final String? url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final address = url;
    if (address == null) return const _BrokenImage();
    final loaded = ref.watch(photoBytesProvider(address));
    return loaded.when(
      data: (data) => Image.memory(
        data,
        fit: fit,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => const _BrokenImage(),
      ),
      loading: () => ColoredBox(color: context.sb.colors.surfaceSunken),
      error: (_, _) => const _BrokenImage(),
    );
  }
}

class _BrokenImage extends StatelessWidget {
  const _BrokenImage();

  @override
  Widget build(BuildContext context) {
    final c = context.sb.colors;
    return ColoredBox(
      color: c.surfaceSunken,
      child: Center(
        child: Icon(Icons.image_not_supported_outlined, color: c.inkMuted),
      ),
    );
  }
}
