import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_models.dart';
import 'map_providers.dart';

class MapLegendPanel extends ConsumerWidget {
  const MapLegendPanel({super.key, required this.blurGridM});

  final int blurGridM;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(mapFiltersProvider);
    final notifier = ref.read(mapFiltersProvider.notifier);
    final theme = Theme.of(context);
    final allNests = filters.nestStatuses.length == codes.nestStatuses.length;
    final noNests = filters.nestStatuses.isEmpty;
    return QaId(
      MapKeys.legendPanel,
      child: Card(
        elevation: 4,
        margin: EdgeInsets.zero,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(12),
          children: [
            Text(t.map.legend.title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(t.map.legend.species, style: theme.textTheme.titleSmall),
            for (final code in codes.species)
              QaId(
                MapKeys.layerSpecies(code),
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: !filters.hiddenSpecies.contains(code),
                  onChanged: (_) => notifier.toggleSpecies(code),
                  secondary: CircleAvatar(
                    radius: 14,
                    backgroundColor: codes.speciesColors[code],
                    child: Text(
                      codes.speciesAbbr[code]!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(speciesLabel(code)),
                ),
              ),
            const Divider(),
            QaId(
              MapKeys.layerNests,
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                tristate: true,
                value: allNests ? true : (noNests ? false : null),
                onChanged: (_) => notifier.setAllNests(noNests || !allNests),
                secondary: const Icon(Icons.egg),
                title: Text(t.map.legend.nests),
                subtitle: Text(t.map.legend.nest_marker),
              ),
            ),
            for (final status in codes.nestStatuses)
              QaId(
                MapKeys.layerNestStatus(status),
                child: CheckboxListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 24),
                  value: filters.nestStatuses.contains(status),
                  onChanged: (_) => notifier.toggleNestStatus(status),
                  secondary: Container(
                    width: 20,
                    height: 20,
                    decoration: BoxDecoration(
                      color: nestStatusColors[status],
                      borderRadius: BorderRadius.circular(5),
                    ),
                  ),
                  title: Text(nestStatusLabel(status)),
                ),
              ),
            const Divider(),
            QaId(
              MapKeys.layerSectors,
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: filters.sectors,
                onChanged: (v) => notifier.setSectors(v ?? false),
                secondary: Icon(
                  Icons.crop_square,
                  color: theme.colorScheme.primary,
                ),
                title: Text(t.map.legend.sectors),
              ),
            ),
            QaId(
              MapKeys.layerBlurCells,
              child: CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: filters.blurCells,
                onChanged: (v) => notifier.setBlurCells(v ?? false),
                secondary: Icon(
                  Icons.grid_4x4,
                  color: theme.colorScheme.tertiary,
                ),
                title: Text(
                  t.map.legend.blur_cells(
                    km: (blurGridM / 1000).toStringAsFixed(0),
                  ),
                ),
                subtitle: Text(t.map.legend.blur_hint),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
