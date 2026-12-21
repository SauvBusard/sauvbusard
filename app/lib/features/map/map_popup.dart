import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../i18n/strings.g.dart';
import 'map_keys.dart';
import 'map_models.dart';

final _format = DateFormat('dd/MM/yyyy HH:mm');

class MapPopup extends ConsumerWidget {
  const MapPopup.observation({
    super.key,
    required MapObservation this.observation,
    required this.blurGridM,
    required this.onClose,
  }) : nest = null;

  const MapPopup.nest({
    super.key,
    required MapNest this.nest,
    required this.blurGridM,
    required this.onClose,
  }) : observation = null;

  final MapObservation? observation;
  final MapNest? nest;
  final int blurGridM;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final o = observation;
    final n = nest;
    final species = o?.species ?? n!.species;
    final blurred = o?.blurred ?? n!.blurred;
    final pseudonym = o?.authorPseudonym ?? n?.authorPseudonym;
    final lines = <String>[
      if (o != null) _format.format(o.observedAt.toLocal()),
      if (n != null) '${nestStatusLabel(n.status)} · ${n.seasonYear}',
      if (pseudonym != null) t.map.popup.by(pseudonym: pseudonym),
      if (o != null) t.map.popup.score(score: o.score.toStringAsFixed(2)),
    ];
    return QaId(
      MapKeys.popup,
      child: Card(
        elevation: 6,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: codes.speciesColors[species],
                    child: Icon(
                      n == null ? Icons.visibility : Icons.egg,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${n == null ? '' : '${t.map.popup.nest} · '}${speciesLabel(species)}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  QaId(
                    MapKeys.popupClose,
                    child: IconButton(
                      tooltip: t.map.popup.close,
                      icon: const Icon(Icons.close),
                      onPressed: onClose,
                    ),
                  ),
                ],
              ),
              for (final line in lines) Text(line),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Chip(
                    avatar: Icon(
                      blurred ? Icons.blur_on : Icons.place,
                      size: 18,
                    ),
                    label: Text(
                      blurred
                          ? t.map.popup.blurred(
                              km: (blurGridM / 1000).toStringAsFixed(0),
                            )
                          : t.map.popup.exact,
                    ),
                  ),
                  QaId(
                    MapKeys.popupOpen,
                    child: FilledButton(
                      onPressed: () => context.push(
                        o != null ? '/observations/${o.id}' : '/nests/${n!.id}',
                      ),
                      child: Text(t.map.popup.open),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
