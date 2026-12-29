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
  final nests = [
    for (final i in group.items)
      if (i.nest != null) i,
  ];
  final observations =
      [
        for (final i in group.items)
          if (i.observation != null) i,
      ]..sort(
        (a, b) =>
            b.observation!.observedAt.compareTo(a.observation!.observedAt),
      );
  return showSbSheet<MapItem>(
    context: context,
    title: group.nestCount == 0
        ? t.map.stack.title(count: group.items.length)
        : t.map.stack.title_with_nests(
            count: group.items.length,
            nests: group.nestCount,
          ),
    action: QaId(
      MapKeys.stackClose,
      child: SbPressable(
        onTap: () => Navigator.of(context, rootNavigator: true).pop(),
        radius: 24,
        semanticLabel: t.map.stack.close,
        excludeChildSemantics: true,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Icon(Icons.close_rounded, color: context.sb.colors.ink),
        ),
      ),
    ),
    builder: (sheetContext) {
      Widget row(MapItem item) => _StackRow(
        item: item,
        own: me != null && item.observation != null && item.author == me,
        unsynced:
            item.observation != null && pending.contains(item.observation!.id),
        onTap: () => Navigator.of(sheetContext).pop(item),
      );
      return QaId(
        MapKeys.stackSheet,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (nests.isNotEmpty) _Section(t.map.stack.nest),
            for (final item in nests) row(item),
            if (observations.isNotEmpty) _Section(t.map.stack.observation),
            for (final item in observations) row(item),
          ],
        ),
      );
    },
  );
}

class _Section extends StatelessWidget {
  const _Section(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: sb.text.label.copyWith(color: sb.colors.inkMuted),
        ),
      ),
    );
  }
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
      if (o?.sex != null) sexLabel(o!.sex!),
      if (o != null) t.map.stack.index(index: o.breedingIndex),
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
