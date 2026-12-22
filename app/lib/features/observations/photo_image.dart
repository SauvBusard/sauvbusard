import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import 'observation_detail_controller.dart';
import 'observation_view.dart';

class PhotoImage extends ConsumerWidget {
  const PhotoImage({
    super.key,
    required this.photo,
    this.full = false,
    this.fit = BoxFit.cover,
  });

  final PhotoRef photo;
  final bool full;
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
    return UrlImage(url: url, fit: fit);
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
