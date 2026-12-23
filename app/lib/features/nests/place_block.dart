import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'nest_draft.dart';
import 'nests_keys.dart';
import 'place_autofill.dart';
import 'places.dart';

class PlaceBlock extends StatelessWidget {
  const PlaceBlock({
    super.key,
    required this.draft,
    required this.autofill,
    required this.commune,
    required this.ready,
    required this.searching,
    required this.onlineError,
    required this.onFill,
    required this.onOnline,
  });

  final NestDraft draft;
  final PlaceAutofill autofill;
  final Commune? commune;
  final bool ready;
  final bool searching;
  final String? onlineError;
  final VoidCallback onFill;
  final VoidCallback onOnline;

  @override
  Widget build(BuildContext context) {
    if (!draft.hasLocation || !ready) return const SizedBox.shrink();
    final sb = context.sb;
    final p = t.places;
    final insee = draft.communeInsee.trim();
    final c = commune;
    final muted = sb.text.caption.copyWith(color: sb.colors.inkMuted);
    final found = autofill.place;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (insee.isNotEmpty)
          QaId(
            NestsKeys.formPlace,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2, right: 12),
                  child: Icon(Icons.place_outlined, color: sb.colors.inkMuted),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c?.label ?? p.unknown_commune(insee: insee),
                        style: sb.text.titleSmall,
                      ),
                      if (c != null && c.departementName.isNotEmpty)
                        Text(
                          p.commune_detail(
                            departement: c.departementName,
                            region: c.regionName,
                          ),
                          style: muted,
                        ),
                      if (autofill.isAuto(PlaceField.commune, draft.communeInsee))
                        QaId(
                          NestsKeys.formPlaceAuto,
                          child: Text(p.auto, style: muted),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (found != null && autofill.differs(draft)) ...[
          const SizedBox(height: 8),
          if (insee.toUpperCase() != found.commune.insee)
            Text(p.differs(commune: found.commune.label), style: muted),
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
            message: p.out_of_area,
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

String distanceLabel(int m) => m < 1000
    ? '${(m / 10).round().clamp(1, 99) * 10} m'
    : '${(m / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
