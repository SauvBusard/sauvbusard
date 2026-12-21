import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../i18n/strings.g.dart';
import 'observation_detail_controller.dart';
import 'observation_view.dart';

class ObservationPhoto extends ConsumerWidget {
  const ObservationPhoto({
    super.key,
    required this.photo,
    required this.height,
    required this.index,
  });

  final PhotoRef photo;
  final double height;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: InteractiveViewer(
            child: _PhotoContent(photo: photo, full: true, fit: BoxFit.contain),
          ),
        ),
      ),
      child: Semantics(
        label: t.observations.photo(n: index + 1),
        image: true,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            height: height,
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: _PhotoContent(
                photo: photo,
                full: false,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoContent extends ConsumerWidget {
  const _PhotoContent({
    required this.photo,
    required this.full,
    required this.fit,
  });

  final PhotoRef photo;
  final bool full;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = photo.bytes;
    if (bytes != null) {
      return Image.memory(bytes, fit: fit, cacheWidth: full ? null : 480);
    }
    final url = full ? (photo.urlFull ?? photo.urlThumb) : photo.urlThumb;
    if (url == null) return const Icon(Icons.image_not_supported_outlined);
    final loaded = ref.watch(photoBytesProvider(url));
    return loaded.when(
      data: (data) => Image.memory(data, fit: fit),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Icon(Icons.image_not_supported_outlined),
    );
  }
}
