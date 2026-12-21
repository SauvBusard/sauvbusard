import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/map_tiles.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_models.dart';
import 'map_providers.dart';

final _dateFormat = DateFormat('dd/MM/yyyy');

class MapFilterStrip extends ConsumerWidget {
  const MapFilterStrip({super.key, required this.visible});

  final VisibleMap visible;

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
    final theme = Theme.of(context);
    String dateText(DateTime? d, String Function({required String date}) f) =>
        f(date: d == null ? t.map.filter.date_unset : _dateFormat.format(d));

    return Material(
      color: theme.colorScheme.surface.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(12),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  QaId(
                    MapKeys.periodAll,
                    child: ChoiceChip(
                      label: Text(t.map.filter.all),
                      selected: filters.period == MapPeriod.all,
                      onSelected: (_) => notifier.setPeriod(MapPeriod.all),
                    ),
                  ),
                  const SizedBox(width: 6),
                  QaId(
                    MapKeys.period30d,
                    child: ChoiceChip(
                      label: Text(t.map.filter.d30),
                      selected: filters.period == MapPeriod.d30,
                      onSelected: (_) => notifier.setPeriod(MapPeriod.d30),
                    ),
                  ),
                  const SizedBox(width: 6),
                  QaId(
                    MapKeys.periodSeason,
                    child: ChoiceChip(
                      label: Text(t.map.filter.season(year: '${now.year}')),
                      selected: filters.period == MapPeriod.season,
                      onSelected: (_) => notifier.setPeriod(MapPeriod.season),
                    ),
                  ),
                  const SizedBox(width: 6),
                  QaId(
                    MapKeys.dateFrom,
                    child: ActionChip(
                      avatar: const Icon(Icons.event, size: 18),
                      label: Text(
                        dateText(filters.from, t.map.filter.date_from),
                      ),
                      onPressed: () => _pick(
                        context,
                        ref,
                        current: filters.from,
                        label: t.map.filter.date_from_label,
                        onPicked: notifier.setFrom,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  QaId(
                    MapKeys.dateTo,
                    child: ActionChip(
                      avatar: const Icon(Icons.event, size: 18),
                      label: Text(dateText(filters.to, t.map.filter.date_to)),
                      onPressed: () => _pick(
                        context,
                        ref,
                        current: filters.to,
                        label: t.map.filter.date_to_label,
                        onPicked: notifier.setTo,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                QaId(
                  MapKeys.basemapPlan,
                  child: ChoiceChip(
                    label: Text(t.map.basemap.plan),
                    selected: filters.basemap == Basemap.plan,
                    onSelected: (_) => notifier.setBasemap(Basemap.plan),
                  ),
                ),
                const SizedBox(width: 6),
                QaId(
                  MapKeys.basemapOrtho,
                  child: ChoiceChip(
                    label: Text(t.map.basemap.ortho),
                    selected: filters.basemap == Basemap.ortho,
                    onSelected: (_) => notifier.setBasemap(Basemap.ortho),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: QaId(
                    MapKeys.count,
                    child: Text(
                      t.map.count(
                        observations: '${visible.observations.length}',
                        nests: '${visible.nests.length}',
                      ),
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
