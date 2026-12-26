import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_markers.dart';

Future<MapItem?> showMapStackSheet(
  BuildContext context,
  MapGroup group, {
  required Set<String> pending,
  required String? me,
}) {
  return showSbSheet<MapItem>(
    context: context,
    title: group.nestCount == 0
        ? t.map.stack.title(count: group.items.length)
        : t.map.stack.title_with_nests(
            count: group.items.length,
            nests: group.nestCount,
          ),
    builder: (sheetContext) => QaId(
      MapKeys.stackSheet,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final item in group.items)
            _StackRow(
              item: item,
              own: me != null && item.observation != null && item.author == me,
              unsynced:
                  item.observation != null &&
                  pending.contains(item.observation!.id),
              onTap: () => Navigator.of(sheetContext).pop(item),
            ),
        ],
      ),
    ),
  );
}

class _StackRow extends StatelessWidget {
  const _StackRow({
    required this.item,
    required this.own,
    required this.unsynced,
    required this.onTap,
  });

  final MapItem item;
  final bool own;
  final bool unsynced;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final o = item.observation;
    final n = item.nest;
    final title = o != null
        ? speciesLabel(o.species)
        : '${t.map.popup.nest} · ${speciesLabel(n!.species)}';
    final subtitle = [
      if (o != null) SbFormat.dateTime(o.observedAt.toLocal()),
      if (n != null) nestStatusLabel(n.status),
      if (item.author != null) t.map.popup.by(pseudonym: item.author!),
    ].join(' · ');
    return SbListRow(
      qaKey: MapKeys.stackItem(item.id),
      entity: true,
      leading: itemBadge(item, own: own, unsynced: unsynced),
      title: title,
      subtitle: subtitle,
      chevron: true,
      onTap: onTap,
    );
  }
}
