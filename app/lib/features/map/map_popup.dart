import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../glossary/glossary_data.dart';
import 'map_keys.dart';
import 'map_markers.dart';

class MapPopup extends StatelessWidget {
  const MapPopup({
    super.key,
    required this.item,
    required this.blurGridM,
    required this.onClose,
    this.own = false,
  });

  final MapItem item;
  final int blurGridM;
  final VoidCallback onClose;
  final bool own;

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
    final title = o == null
        ? '${t.map.popup.nest} · ${speciesLabel(item.species)}'
        : speciesLabel(item.species);
    final km = (blurGridM / 1000).toStringAsFixed(0);
    return SbCard(
      floating: true,
      qaKey: MapKeys.popup,
      padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              itemBadge(item, own: own),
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
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 4),
            child: Text(_meta(), style: sb.text.body),
          ),
          if (author != null || o != null)
            Padding(
              padding: const EdgeInsets.only(right: 12, top: 4),
              child: Wrap(
                spacing: 8,
                children: [
                  if (author != null)
                    Text(
                      t.map.popup.by(pseudonym: author),
                      style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                    ),
                  if (author != null && o != null)
                    Text(
                      '·',
                      style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                    ),
                  if (o != null)
                    Text(
                      t.map.popup.score(score: SbFormat.decimal(o.score)),
                      style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: 12, top: 8),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                item.blurred
                    ? SbStatusPill(
                        tone: SbTone.info,
                        sbIcon: SbIcons.blurCell,
                        label: t.map.popup.blurred(km: km),
                      )
                    : SbStatusPill(
                        icon: Icons.place_outlined,
                        label: t.map.popup.exact,
                      ),
                SbButton(
                  qaKey: MapKeys.popupOpen,
                  label: t.map.popup.open,
                  leading: const Icon(Icons.chevron_right_rounded),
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
