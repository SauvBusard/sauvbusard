import 'package:flutter/services.dart';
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
  color: sb.colors.surface,
  borderRadius: BorderRadius.circular(SbRadius.m),
  border: Border.all(
    color: sb.isSun ? sb.colors.lineStrong : sb.colors.line,
    width: sb.borderWidth,
  ),
  boxShadow: sb.floatShadow,
);

class MapLayersButton extends StatelessWidget {
  const MapLayersButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return QaId(
      MapKeys.layers,
      child: SbPressable(
        onTap: onTap,
        radius: SbRadius.m,
        semanticLabel: t.map.layers.button_label,
        excludeChildSemantics: true,
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: _floatMaxTextScale,
          child: Container(
            constraints: const BoxConstraints(
              minWidth: mapFloatSize,
              minHeight: mapFloatSize,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: _floatDecoration(sb),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.layers_outlined, size: 24, color: c.ink),
                const SizedBox(height: 2),
                Text(
                  t.map.layers.button,
                  maxLines: 1,
                  style: sb.text.labelSmall.copyWith(color: c.ink),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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

Future<void> showMapLayersSheet(BuildContext context) {
  return showSbSheet<void>(
    context: context,
    title: t.map.layers.title,
    action: Builder(
      builder: (sheetContext) => SbButton(
        qaKey: MapKeys.layersClose,
        kind: SbButtonKind.text,
        label: t.map.layers.close,
        onPressed: () => Navigator.of(sheetContext).pop(),
      ),
    ),
    builder: (_) => const QaId(MapKeys.layersSheet, child: _LayersSheetBody()),
  );
}

class _LayersSheetBody extends ConsumerWidget {
  const _LayersSheetBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final filters = ref.watch(mapFiltersProvider);
    final notifier = ref.read(mapFiltersProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            const gap = 12.0;
            final count = Basemap.values.length;
            final width = ((constraints.maxWidth - gap * (count - 1)) / count)
                .clamp(0.0, 168.0);
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [
                for (final b in Basemap.values)
                  SizedBox(
                    width: width,
                    child: _BasemapOption(
                      basemap: b,
                      selected: filters.basemap == b,
                      onTap: () => notifier.setBasemap(b),
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text(
            t.map.layers.details,
            style: sb.text.label.copyWith(color: c.inkMuted),
          ),
        ),
        const SizedBox(height: 4),
        SbListRow(
          qaKey: MapKeys.layerSectors,
          title: t.map.legend.sectors,
          leading: Icon(Icons.crop_square_rounded, color: c.primary),
          switchValue: filters.sectors,
          onSwitch: notifier.setSectors,
        ),
        const SizedBox(height: 8),
        Text(
          t.map.layers.credit,
          style: sb.text.caption.copyWith(color: c.inkMuted),
        ),
      ],
    );
  }
}

class _BasemapOption extends StatelessWidget {
  const _BasemapOption({
    required this.basemap,
    required this.selected,
    required this.onTap,
  });

  final Basemap basemap;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final label = basemapLabel(basemap);
    return QaId(
      MapKeys.layersOption(basemap.name),
      child: SbPressable(
        onTap: () {
          if (!selected) HapticFeedback.selectionClick();
          onTap();
        },
        radius: SbRadius.m,
        selected: selected,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(SbRadius.m),
                        border: Border.all(
                          color: selected
                              ? c.primary
                              : (sb.isSun ? c.lineStrong : c.line),
                          width: selected ? 4 : (sb.isSun ? 2 : 1),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(SbRadius.m),
                        child: Image.asset(
                          basemapPreview(basemap),
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    if (selected)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: c.onPrimary, width: 2),
                          ),
                          child: SbCheckMark(
                            size: 26,
                            color: c.onPrimary,
                            background: c.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: sb.text.label.copyWith(
                  color: selected ? c.primary : c.ink,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
