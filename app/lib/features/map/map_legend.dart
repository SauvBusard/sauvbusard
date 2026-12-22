import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_providers.dart';

class MapLegendPanel extends ConsumerWidget {
  const MapLegendPanel({super.key, required this.blurGridM});

  final int blurGridM;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(mapFiltersProvider);
    final notifier = ref.read(mapFiltersProvider.notifier);
    final sb = context.sb;
    final c = sb.colors;
    final noNests = filters.nestStatuses.isEmpty;
    final km = (blurGridM / 1000).toStringAsFixed(0);
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    final reset = SbButton(
      qaKey: MapKeys.filterReset,
      kind: SbButtonKind.text,
      label: t.map.legend.reset,
      onPressed: notifier.reset,
    );
    return SbPanel(
      qaKey: MapKeys.legendPanel,
      initialSize: 0.62,
      title: t.map.legend.title,
      action: large ? null : reset,
      builder: (context, controller) => SingleChildScrollView(
        controller: controller,
        padding: EdgeInsets.fromLTRB(
          sb.margin,
          0,
          sb.margin,
          40 + 52 * MediaQuery.textScalerOf(context).scale(16) / 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (large) Align(alignment: Alignment.centerLeft, child: reset),
            _SectionTitle(t.map.legend.species),
            _ChipGrid([
              for (final code in codes.species)
                LegendChip(
                  qaKey: MapKeys.layerSpecies(code),
                  label: speciesLabel(code),
                  on: !filters.hiddenSpecies.contains(code),
                  leading: SbSpeciesBadge(species: code, size: 36),
                  onTap: () => notifier.toggleSpecies(code),
                ),
            ]),
            const SizedBox(height: 8),
            SbListRow(
              qaKey: MapKeys.layerNests,
              title: t.map.legend.nests,
              switchValue: !noNests,
              onSwitch: notifier.setAllNests,
            ),
            _ChipGrid([
              for (final status in codes.nestStatuses)
                LegendChip(
                  qaKey: MapKeys.layerNestStatus(status),
                  label: nestStatusLabel(status),
                  on: filters.nestStatuses.contains(status),
                  leading: SbNestBadge(
                    status: status,
                    size: 36,
                    reduceFinal: false,
                  ),
                  onTap: () => notifier.toggleNestStatus(status),
                ),
            ]),
            const SizedBox(height: 8),
            _SectionTitle(t.map.legend.layers),
            SbListRow(
              qaKey: MapKeys.layerSectors,
              title: t.map.legend.sectors,
              leading: Icon(Icons.crop_square_rounded, color: c.primary),
              switchValue: filters.sectors,
              onSwitch: notifier.setSectors,
            ),
            SbListRow(
              qaKey: MapKeys.layerBlurCells,
              title: t.map.legend.blur_cells(km: km),
              subtitle: t.map.legend.blur_hint(km: km),
              leading: SbIcon(SbIcons.blurCell, color: c.info),
              switchValue: filters.blurCells,
              onSwitch: notifier.setBlurCells,
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: SbButton(
                qaKey: MapKeys.refresh,
                kind: SbButtonKind.outline,
                label: t.map.refresh,
                leading: const Icon(Icons.refresh_rounded),
                onPressed: () => ref.read(remoteMapProvider.notifier).refresh(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: sb.text.label.copyWith(color: sb.colors.inkMuted),
        ),
      ),
    );
  }
}

class _ChipGrid extends StatelessWidget {
  const _ChipGrid(this.chips);

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.textScalerOf(context).scale(16) > 24;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = wide ? 1 : 2;
        final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
        return Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final chip in chips) SizedBox(width: width, child: chip),
          ],
        );
      },
    );
  }
}

class LegendChip extends StatelessWidget {
  const LegendChip({
    super.key,
    required this.label,
    required this.on,
    required this.leading,
    required this.onTap,
    this.qaKey,
  });

  final String label;
  final bool on;
  final Widget leading;
  final VoidCallback onTap;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final body = Container(
      constraints: BoxConstraints(minHeight: sb.isSun ? 60 : 52),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: on ? c.primaryContainer : c.surfaceSunken,
        borderRadius: BorderRadius.circular(SbRadius.s),
        border: Border.all(
          color: on ? c.primary : (sb.isSun ? c.lineStrong : c.line),
          width: on ? 2 : sb.borderWidth,
        ),
      ),
      child: Row(
        children: [
          Opacity(opacity: on ? 1 : 0.5, child: leading),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: sb.text.bodySmall.copyWith(
                color: on ? c.onPrimaryContainer : c.inkMuted,
                fontWeight: on ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          if (on)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: SbCheckMark(
                size: 18,
                color: c.onPrimary,
                background: c.primary,
              ),
            ),
        ],
      ),
    );
    return sbQa(
      qaKey,
      SbPressable(
        onTap: onTap,
        radius: SbRadius.s,
        toggled: on,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: body,
      ),
    );
  }
}
