import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../glossary/glossary_data.dart';
import '../observations/observation_view.dart' show votesInWords;
import 'map_keys.dart';
import 'map_markers.dart';

class MapPopup extends StatelessWidget {
  const MapPopup({
    super.key,
    required this.item,
    required this.onClose,
    this.own = false,
    this.unsynced = false,
    this.onBack,
  });

  final MapItem item;
  final VoidCallback onClose;
  final bool own;
  final bool unsynced;
  final VoidCallback? onBack;

  String _meta() {
    final o = item.observation;
    if (o != null) {
      return [
        if (o.sex != null) sexLabel(o.sex!),
        breedingLine(o.breedingIndex),
        SbFormat.dateTime(o.observedAt.toLocal()),
      ].join(' · ');
    }
    final n = item.nest!;
    return '${nestStatusLabel(n.status)} · ${t.map.popup.season(year: n.seasonYear)}';
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final o = item.observation;
    final author = item.author;
    final votes = o == null ? '' : votesInWords(o.votesUp, o.votesDown);
    final title = o == null
        ? '${t.map.popup.nest} · ${speciesLabel(item.species)}'
        : speciesLabel(item.species);
    final scrollable = Flexible(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 12, top: 4),
              child: Text(_meta(), style: sb.text.body),
            ),
            if (author != null || votes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(right: 12, top: 4),
                child: Wrap(
                  spacing: 8,
                  children: [
                    for (final (i, part) in [
                      if (author != null) t.map.popup.by(pseudonym: author),
                      if (votes.isNotEmpty) votes,
                    ].indexed) ...[
                      if (i > 0)
                        Text(
                          '·',
                          style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                        ),
                      Text(
                        part,
                        style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    return SbCard(
      floating: true,
      qaKey: MapKeys.popup,
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onBack != null)
            Align(
              alignment: Alignment.centerLeft,
              child: SbButton(
                qaKey: MapKeys.popupBack,
                label: t.map.popup.back,
                kind: SbButtonKind.text,
                leading: const Icon(Icons.arrow_back_rounded),
                onPressed: onBack,
              ),
            ),
          Row(
            children: [
              itemBadge(item, own: own, unsynced: unsynced),
              const SizedBox(width: 12),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: sb.text.title),
                ),
              ),
              QaId(
                MapKeys.popupClose,
                child: SbPressable(
                  onTap: onClose,
                  radius: 24,
                  semanticLabel: t.map.popup.close,
                  excludeChildSemantics: true,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(Icons.close_rounded, color: c.ink),
                  ),
                ),
              ),
            ],
          ),
          scrollable,
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SbButton(
                  qaKey: MapKeys.popupJoin,
                  label: t.map.popup.join,
                  kind: SbButtonKind.outline,
                  leading: const Icon(Icons.near_me_outlined),
                  onPressed: () => context.push(
                    o != null ? '/join/${o.id}' : '/join/${item.id}?kind=nest',
                  ),
                ),
                SbButton(
                  qaKey: MapKeys.popupOpen,
                  label: t.map.popup.open,
                  kind: SbButtonKind.tonal,
                  onPressed: () => context.push(
                    o != null ? '/observations/${o.id}' : '/nests/${item.id}',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
