import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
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

List<String> mapFilterSummary(MapFilters filters, DateTime now) {
  final hidden = filters.hiddenSpecies;
  return [
    if (hidden.length == 1)
      t.map.legend.summary_species_one(name: speciesLabel(hidden.first))
    else if (hidden.length > 1)
      t.map.legend.summary_species_other(count: '${hidden.length}'),
    if (filters.nestStatuses.isEmpty)
      t.map.legend.summary_nests_none
    else if (filters.nestStatuses.length != codes.nestStatuses.length)
      t.map.legend.summary_nests_some,
    if (filters.from != null ||
        filters.to != null ||
        filters.period == MapPeriod.range)
      t.map.filter.dates
    else if (filters.period == MapPeriod.d30)
      t.map.filter.d30
    else if (filters.period == MapPeriod.season)
      t.map.filter.season(year: '${now.year}'),
  ];
}

class MapPeriodFilter extends ConsumerStatefulWidget {
  const MapPeriodFilter({super.key});

  @override
  ConsumerState<MapPeriodFilter> createState() => _MapPeriodFilterState();
}

class _MapPeriodFilterState extends ConsumerState<MapPeriodFilter> {
  bool? _expanded;

  Future<void> _pick({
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

  Widget _dateChip({
    required String qaKey,
    required String clearKey,
    required String clearLabel,
    required DateTime? value,
    required String unset,
    required String Function(String) set,
    required String pickerLabel,
    required void Function(DateTime) onPicked,
    required VoidCallback onClear,
  }) {
    final sb = context.sb;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        MapChip(
          qaKey: qaKey,
          icon: Icons.event_rounded,
          label: value == null ? unset : set(SbFormat.date(value)),
          selected: value != null,
          onTap: () =>
              _pick(current: value, label: pickerLabel, onPicked: onPicked),
        ),
        if (value != null)
          QaId(
            clearKey,
            child: SbPressable(
              onTap: onClear,
              radius: 24,
              semanticLabel: clearLabel,
              excludeChildSemantics: true,
              child: SizedBox(
                width: sb.isSun ? 56 : 48,
                height: sb.isSun ? 56 : 48,
                child: Center(
                  child: Icon(
                    Icons.close_rounded,
                    size: 22,
                    color: sb.colors.ink,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final filters = ref.watch(mapFiltersProvider);
    final notifier = ref.read(mapFiltersProvider.notifier);
    final now = ref.watch(clockProvider).now();
    final from = filters.from;
    final to = filters.to;
    final expanded = _expanded ?? (from != null || to != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            MapChip(
              qaKey: MapKeys.periodAll,
              label: t.map.filter.all,
              selected: filters.period == MapPeriod.all,
              onTap: () => notifier.setPeriod(MapPeriod.all),
            ),
            MapChip(
              qaKey: MapKeys.period30d,
              label: t.map.filter.d30,
              selected: filters.period == MapPeriod.d30,
              onTap: () => notifier.setPeriod(MapPeriod.d30),
            ),
            MapChip(
              qaKey: MapKeys.periodSeason,
              label: t.map.filter.season(year: '${now.year}'),
              selected: filters.period == MapPeriod.season,
              onTap: () => notifier.setPeriod(MapPeriod.season),
            ),
          ],
        ),
        SbListRow(
          qaKey: MapKeys.datesToggle,
          title: t.map.filter.dates,
          trailing: Icon(
            expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
            color: context.sb.colors.inkMuted,
          ),
          onTap: () => setState(() => _expanded = !expanded),
        ),
        if (expanded)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _dateChip(
                qaKey: MapKeys.dateFrom,
                clearKey: MapKeys.dateFromClear,
                clearLabel: t.map.filter.date_from_clear,
                value: from,
                unset: t.map.filter.date_from_unset,
                set: (date) => t.map.filter.date_from(date: date),
                pickerLabel: t.map.filter.date_from_label,
                onPicked: notifier.setFrom,
                onClear: notifier.clearFrom,
              ),
              _dateChip(
                qaKey: MapKeys.dateTo,
                clearKey: MapKeys.dateToClear,
                clearLabel: t.map.filter.date_to_clear,
                value: to,
                unset: t.map.filter.date_to_unset,
                set: (date) => t.map.filter.date_to(date: date),
                pickerLabel: t.map.filter.date_to_label,
                onPicked: notifier.setTo,
                onClear: notifier.clearTo,
              ),
            ],
          ),
      ],
    );
  }
}

class MapFilterPill extends ConsumerWidget {
  const MapFilterPill({
    super.key,
    required this.active,
    required this.countText,
    required this.total,
    required this.onTap,
  });

  final bool active;
  final String countText;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final large = MediaQuery.textScalerOf(context).scale(16) > 22;
    final loading = ref.watch(
      remoteMapProvider.select((r) => r.isLoading && !r.hasValue),
    );
    final filters = ref.watch(mapFiltersProvider);
    final visible = ref.watch(visibleMapProvider);
    final summary = mapFilterSummary(filters, ref.watch(clockProvider).now());
    final isActive = active && summary.isNotEmpty;
    final shortCount = loading
        ? t.map.loading_short
        : t.map.count_short(
            observations: SbFormat.integer(visible.observations.length),
            nests: SbFormat.integer(visible.nests.length),
          );
    final fullCount = loading ? t.map.loading_short : countText;
    final title = isActive
        ? (summary.length == 1
              ? t.map.legend.pill_active_one
              : t.map.legend.pill_active_other(count: '${summary.length}'))
        : t.map.legend.open;
    final fg = isActive ? c.onPrimaryContainer : c.ink;
    final muted = isActive ? c.onPrimaryContainer : c.inkMuted;
    final countStyle = sb.text.bodySmall.copyWith(
      color: muted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final Widget text;
    if (large) {
      text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sb.text.label.copyWith(color: fg),
          ),
          QaId(
            MapKeys.count,
            child: Text(
              shortCount,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: countStyle,
            ),
          ),
        ],
      );
    } else if (isActive) {
      text = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: sb.text.label.copyWith(color: fg),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              QaId(MapKeys.count, child: Text(shortCount, style: countStyle)),
              Text(' · ', style: countStyle),
              Flexible(
                child: Text(
                  summary.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: countStyle,
                ),
              ),
            ],
          ),
        ],
      );
    } else {
      text = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, style: sb.text.label.copyWith(color: fg)),
          Text(' · ', style: sb.text.label.copyWith(color: c.inkMuted)),
          Flexible(
            child: QaId(
              MapKeys.count,
              child: Text(
                fullCount,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: sb.text.bodySmall.copyWith(
                  color: c.ink,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      );
    }
    final body = Container(
      constraints: const BoxConstraints(minHeight: 48),
      padding: const EdgeInsets.fromLTRB(14, 6, 16, 6),
      decoration: BoxDecoration(
        color: isActive ? c.primaryContainer : c.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isActive ? c.primary : (sb.isSun ? c.lineStrong : c.line),
          width: sb.borderWidth,
        ),
        boxShadow: sb.floatShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.tune_rounded, size: 22, color: fg),
          const SizedBox(width: 8),
          Flexible(child: text),
        ],
      ),
    );
    final label = t.map.legend.open;
    return QaId(
      MapKeys.legendToggle,
      child: SbPressable(
        onTap: onTap,
        radius: 24,
        semanticLabel: isActive
            ? '$label, ${t.map.filter.active}. ${summary.join(', ')}. $fullCount'
            : '$label. $fullCount',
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
    final state = switch (mode) {
      PositionMode.free => null,
      PositionMode.centered => t.map.position.state_centered,
      PositionMode.following => t.map.position.state_following,
    };
    final active = mode != PositionMode.free;
    final following = mode == PositionMode.following;
    return QaId(
      MapKeys.myLocation,
      child: Semantics(
        value: state,
        child: SbPressable(
          onTap: onTap,
          radius: SbRadius.m,
          semanticLabel: label,
          excludeChildSemantics: true,
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: active ? c.primaryContainer : c.surface,
              borderRadius: BorderRadius.circular(SbRadius.m),
              border: Border.all(
                color: active ? c.primary : (sb.isSun ? c.lineStrong : c.line),
                width: following ? sb.borderWidth + 2 : sb.borderWidth,
              ),
              boxShadow: sb.floatShadow,
            ),
            child: Icon(
              icon,
              size: 26,
              color: active ? c.onPrimaryContainer : c.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class MapFreshnessChip extends StatelessWidget {
  const MapFreshnessChip({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.cached,
    required this.loading,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final bool cached;
  final bool loading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final tone = cached ? sbToneColors(sb, SbTone.info) : null;
    final bg = tone?.bg ?? c.surface;
    final fg = tone?.fg ?? c.ink;
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 40),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: sb.isSun ? c.lineStrong : c.line,
          width: sb.borderWidth,
        ),
        boxShadow: sb.floatShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (cached && !loading)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Icon(Icons.cloud_off_rounded, size: 18, color: fg),
            ),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sb.text.label.copyWith(color: fg),
            ),
          ),
          const SizedBox(width: 8),
          loading
              ? SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: c.primary,
                  ),
                )
              : Icon(Icons.refresh_rounded, size: 18, color: fg),
        ],
      ),
    );
    return QaId(
      MapKeys.refresh,
      child: SbPressable(
        onTap: onTap,
        radius: 24,
        semanticLabel: semanticLabel,
        excludeChildSemantics: true,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Center(widthFactor: 1, heightFactor: 1, child: pill),
        ),
      ),
    );
  }
}
