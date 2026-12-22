import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/map_tiles.dart' show Basemap;
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_models.dart';
import 'map_providers.dart';

enum PositionMode { free, centered, following }

class MapChip extends StatelessWidget {
  const MapChip({
    super.key,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.icon,
    this.tone,
    this.qaKey,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final IconData? icon;
  final SbTone? tone;
  final String? qaKey;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final toneColors = tone == null ? null : sbToneColors(sb, tone!);
    final bg = selected ? c.primary : (toneColors?.bg ?? c.surface);
    final fg = selected ? c.onPrimary : (toneColors?.fg ?? c.ink);
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: selected ? c.primary : (sb.isSun ? c.lineStrong : c.line),
          width: sb.borderWidth,
        ),
        boxShadow: sb.floatShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (selected)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(Icons.check_rounded, size: 18, color: fg),
            )
          else if (icon != null)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(icon, size: 18, color: fg),
            ),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sb.text.label.copyWith(color: fg),
            ),
          ),
        ],
      ),
    );
    return sbQa(
      qaKey,
      SbPressable(
        onTap: onTap,
        radius: 24,
        selected: selected,
        semanticLabel: semanticLabel ?? label,
        excludeChildSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(widthFactor: 1, heightFactor: 1, child: pill),
        ),
      ),
    );
  }
}

class MapPeriodBar extends ConsumerWidget {
  const MapPeriodBar({super.key});

  Future<void> _pick(
    BuildContext context,
    WidgetRef ref, {
    required DateTime? current,
    required String label,
    required void Function(DateTime) onPicked,
  }) async {
    final now = ref.read(clockProvider).now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: label,
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (picked != null) onPicked(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(mapFiltersProvider);
    final notifier = ref.read(mapFiltersProvider.notifier);
    final now = ref.watch(clockProvider).now();
    final from = filters.from;
    final to = filters.to;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          MapChip(
            qaKey: MapKeys.periodAll,
            label: t.map.filter.all,
            selected: filters.period == MapPeriod.all,
            onTap: () => notifier.setPeriod(MapPeriod.all),
          ),
          const SizedBox(width: 8),
          MapChip(
            qaKey: MapKeys.period30d,
            label: t.map.filter.d30,
            selected: filters.period == MapPeriod.d30,
            onTap: () => notifier.setPeriod(MapPeriod.d30),
          ),
          const SizedBox(width: 8),
          MapChip(
            qaKey: MapKeys.periodSeason,
            label: t.map.filter.season(year: '${now.year}'),
            selected: filters.period == MapPeriod.season,
            onTap: () => notifier.setPeriod(MapPeriod.season),
          ),
          const SizedBox(width: 8),
          MapChip(
            qaKey: MapKeys.dateFrom,
            icon: Icons.event_rounded,
            label: from == null
                ? t.map.filter.date_from_unset
                : t.map.filter.date_from(date: SbFormat.shortDate(from)),
            selected: from != null,
            onTap: () => _pick(
              context,
              ref,
              current: from,
              label: t.map.filter.date_from_label,
              onPicked: notifier.setFrom,
            ),
          ),
          const SizedBox(width: 8),
          MapChip(
            qaKey: MapKeys.dateTo,
            icon: Icons.event_rounded,
            label: to == null
                ? t.map.filter.date_to_unset
                : t.map.filter.date_to(date: SbFormat.shortDate(to)),
            selected: to != null,
            onTap: () => _pick(
              context,
              ref,
              current: to,
              label: t.map.filter.date_to_label,
              onPicked: notifier.setTo,
            ),
          ),
        ],
      ),
    );
  }
}

class MapBasemapControl extends ConsumerWidget {
  const MapBasemapControl({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final basemap = ref.watch(mapFiltersProvider.select((f) => f.basemap));
    final notifier = ref.read(mapFiltersProvider.notifier);
    Widget item(Basemap value, String label, String key, Color swatch) {
      final selected = basemap == value;
      final fg = selected ? c.onPrimary : c.ink;
      return sbQa(
        key,
        SbPressable(
          onTap: () => notifier.setBasemap(value),
          radius: SbRadius.s,
          selected: selected,
          semanticLabel: label,
          excludeChildSemantics: true,
          child: Container(
            constraints: BoxConstraints(minHeight: 48, minWidth: sb.target),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: selected ? c.primary : Colors.transparent,
              borderRadius: BorderRadius.circular(SbRadius.s),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 24,
                  height: 14,
                  decoration: BoxDecoration(
                    color: swatch,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: fg, width: 1),
                  ),
                ),
                const SizedBox(height: 2),
                Text(label, style: sb.text.labelSmall.copyWith(color: fg)),
              ],
            ),
          ),
        ),
      );
    }

    return IntrinsicWidth(
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(SbRadius.m),
          border: Border.all(
            color: sb.isSun ? c.lineStrong : c.line,
            width: sb.borderWidth,
          ),
          boxShadow: sb.floatShadow,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            item(
              Basemap.plan,
              t.map.basemap.plan,
              MapKeys.basemapPlan,
              const Color(0xFFE3EAD3),
            ),
            item(
              Basemap.ortho,
              t.map.basemap.ortho,
              MapKeys.basemapOrtho,
              const Color(0xFF4F6B3A),
            ),
          ],
        ),
      ),
    );
  }
}

class MapFilterPill extends StatelessWidget {
  const MapFilterPill({
    super.key,
    required this.open,
    required this.active,
    required this.countText,
    required this.onTap,
  });

  final bool open;
  final bool active;
  final String countText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final label = open ? t.map.legend.close : t.map.legend.open;
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    final count = QaId(
      MapKeys.count,
      child: Text(
        countText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: sb.text.bodySmall.copyWith(
          color: c.ink,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
    final body = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: open ? c.primary : (sb.isSun ? c.lineStrong : c.line),
          width: open ? 2 : sb.borderWidth,
        ),
        boxShadow: sb.floatShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                open ? Icons.close_rounded : Icons.tune_rounded,
                size: 22,
                color: c.ink,
              ),
              if (active && !open)
                Positioned(
                  right: -3,
                  top: -3,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: c.accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: c.ink, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(width: 8),
          if (large)
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label, style: sb.text.label),
                  count,
                ],
              ),
            )
          else ...[
            Text(label, style: sb.text.label),
            Text(' · ', style: sb.text.label.copyWith(color: c.inkMuted)),
            Flexible(child: count),
          ],
        ],
      ),
    );
    return QaId(
      MapKeys.legendToggle,
      child: SbPressable(
        onTap: onTap,
        radius: 24,
        toggled: open,
        semanticLabel: active && !open
            ? '$label, ${t.map.filter.active}. $countText'
            : '$label. $countText',
        excludeChildSemantics: true,
        child: body,
      ),
    );
  }
}

class MapPositionButton extends StatelessWidget {
  const MapPositionButton({super.key, required this.mode, required this.onTap});

  final PositionMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final (icon, label) = switch (mode) {
      PositionMode.free => (Icons.my_location_outlined, t.map.position.center),
      PositionMode.centered => (Icons.my_location, t.map.position.follow),
      PositionMode.following => (Icons.navigation_rounded, t.map.position.free),
    };
    final active = mode != PositionMode.free;
    return QaId(
      MapKeys.myLocation,
      child: SbPressable(
        onTap: onTap,
        radius: SbRadius.m,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: active ? c.primary : c.surface,
            borderRadius: BorderRadius.circular(SbRadius.m),
            border: Border.all(
              color: active ? c.primary : (sb.isSun ? c.lineStrong : c.line),
              width: sb.borderWidth,
            ),
            boxShadow: sb.floatShadow,
          ),
          child: Icon(icon, size: 26, color: active ? c.onPrimary : c.ink),
        ),
      ),
    );
  }
}
