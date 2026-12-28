import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'nest_draft.dart';
import 'nests_keys.dart';
import 'place_autofill.dart';
import 'territory_notice.dart';

class PlaceBlock extends StatelessWidget {
  const PlaceBlock({
    super.key,
    required this.draft,
    required this.autofill,
    required this.ready,
    required this.searching,
    required this.onlineError,
    required this.onFill,
    required this.onOnline,
    required this.territoryLabel,
    this.communeLabel,
  });

  final NestDraft draft;
  final PlaceAutofill autofill;
  final bool ready;
  final bool searching;
  final String? onlineError;
  final VoidCallback onFill;
  final VoidCallback onOnline;
  final String territoryLabel;
  final String? communeLabel;

  @override
  Widget build(BuildContext context) {
    if (!draft.hasLocation || !ready) return const SizedBox.shrink();
    final sb = context.sb;
    final p = t.places;
    final insee = draft.communeInsee.trim();
    final muted = sb.text.caption.copyWith(color: sb.colors.inkMuted);
    final found = autofill.place;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TerritoryNotice(lat: draft.lat, lon: draft.lon),
        if (found != null && autofill.differs(draft)) ...[
          if (insee.toUpperCase() != found.commune.insee)
            Text(p.differs(commune: found.commune.label), style: muted),
          Text(
            p.fill_changes(items: _changes(draft).join(' ; ')),
            style: muted,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SbButton(
              qaKey: NestsKeys.formPlaceFill,
              label: p.fill,
              kind: SbButtonKind.text,
              leading: const Icon(Icons.auto_fix_high_rounded),
              onPressed: onFill,
            ),
          ),
        ],
        if (autofill.outOfArea) ...[
          SbNotice(
            kind: SbNoticeKind.info,
            qaKey: NestsKeys.formPlaceOutOfArea,
            message: p.out_of_area(territory: territoryLabel),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SbButton(
              qaKey: NestsKeys.formPlaceOnline,
              label: p.online,
              kind: SbButtonKind.outline,
              leading: const Icon(Icons.travel_explore_rounded),
              loading: searching,
              onPressed: searching ? null : onOnline,
            ),
          ),
          const SizedBox(height: 4),
          Text(p.online_hint, style: muted),
          if (onlineError != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: QaId(
                NestsKeys.formPlaceOnlineError,
                child: Text(
                  onlineError!,
                  style: sb.text.caption.copyWith(color: sb.colors.danger),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

extension on PlaceBlock {
  List<String> _changes(NestDraft draft) {
    final p = t.places;
    String shown(String value) => value.isEmpty ? p.empty_value : '« $value »';
    return [
      for (final c in autofill.changes(draft))
        switch (c.field) {
          PlaceField.commune =>
            '${p.commune} : ${c.from.isEmpty ? p.empty_value : (communeLabel ?? c.from)} → ${c.to}',
          _ => '${t.nests.fields.lieu_dit} : ${shown(c.from)} → ${shown(c.to)}',
        },
    ];
  }
}

String distanceLabel(int m) => m < 1000
    ? '${(m / 10).round().clamp(1, 99) * 10}\u00a0m'
    : '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')}\u00a0km';
