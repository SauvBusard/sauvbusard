import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/map_tiles.dart' show Basemap;
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_providers.dart';

String basemapPreview(Basemap b) => 'assets/map/basemap_${b.name}.jpg';

String basemapLabel(Basemap b) => switch (b) {
  Basemap.plan => t.map.basemap.plan,
  Basemap.ortho => t.map.basemap.ortho,
};

String basemapShortLabel(Basemap b) => switch (b) {
  Basemap.plan => t.map.basemap.plan_short,
  Basemap.ortho => t.map.basemap.ortho_short,
};

Basemap otherBasemap(Basemap b) =>
    Basemap.values[(b.index + 1) % Basemap.values.length];

const mapFloatSize = 56.0;
const _floatMaxTextScale = 1.5;

BoxDecoration _floatDecoration(SbTheme sb) => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(SbRadius.m),
  border: Border.all(
    color: sb.isSun ? sb.colors.lineStrong : sb.colors.line,
    width: sb.borderWidth,
  ),
  boxShadow: sb.floatShadow,
);

class MapQuickBasemap extends ConsumerWidget {
  const MapQuickBasemap({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final current = ref.watch(mapFiltersProvider.select((f) => f.basemap));
    final next = otherBasemap(current);
    final strip = Colors.black.withValues(alpha: sb.isSun ? 0.85 : 0.62);
    return QaId(
      MapKeys.layersQuick,
      child: SbPressable(
        onTap: () => ref.read(mapFiltersProvider.notifier).setBasemap(next),
        radius: SbRadius.m,
        haptic: true,
        semanticLabel: t.map.layers.quick(name: basemapLabel(next)),
        excludeChildSemantics: true,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: _floatMaxTextScale,
          child: Container(
            width: mapFloatSize,
            height: mapFloatSize,
            decoration: _floatDecoration(sb),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(SbRadius.m - sb.borderWidth),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    basemapPreview(next),
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                  Align(
                    alignment: Alignment.topLeft,
                    child: Container(
                      margin: const EdgeInsets.all(3),
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: strip,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.layers_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: double.infinity,
                      color: strip,
                      padding: const EdgeInsets.symmetric(vertical: 1),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          basemapShortLabel(next),
                          maxLines: 1,
                          style: sb.text.labelSmall.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
