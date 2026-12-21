import 'package:material_ui/material_ui.dart';

import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'capture_keys.dart';

Future<int?> showBehaviourHelp(BuildContext context, {required int selected}) {
  return showSbSheet<int>(
    context: context,
    title: t.capture.behaviour_help_title,
    builder: (sheet) {
      final sb = sheet.sb;
      final c = sb.colors;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              t.capture.behaviour_help_hint,
              style: sb.text.bodySmall.copyWith(color: c.inkMuted),
            ),
          ),
          for (final index in codes.breedingIndices)
            sbQa(
              '${CaptureKeys.behaviourHelp}.option.${index == 0 ? 'none' : index}',
              SbPressable(
                onTap: () => Navigator.of(sheet).pop(index),
                haptic: true,
                selected: index == selected,
                inGroup: true,
                radius: SbRadius.s,
                semanticLabel: _semantic(index),
                excludeChildSemantics: true,
                child: Container(
                  constraints: BoxConstraints(minHeight: sb.target + 8),
                  margin: const EdgeInsets.only(bottom: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  decoration: BoxDecoration(
                    color: index == selected ? c.primaryContainer : null,
                    borderRadius: BorderRadius.circular(SbRadius.s),
                  ),
                  child: Row(
                    children: [
                      SbIcon(
                        sbBreedingIcon(index) ?? SbIcons.speciesUnknown,
                        size: 32,
                        color: c.ink,
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 20,
                        child: Text(
                          index == 0 ? '\u2013' : '$index',
                          style: sb.text.label.copyWith(
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(breedingShortLabel(index), style: sb.text.label),
                            Text(
                              breedingLabel(index),
                              style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                            ),
                          ],
                        ),
                      ),
                      if (index >= codes.sensitiveBreedingIndex)
                        Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Icon(Icons.shield_outlined, size: 18, color: c.inkMuted),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

String _semantic(int index) => index >= codes.sensitiveBreedingIndex
    ? t.capture.behaviour_semantic_sensitive(index: index, label: breedingLabel(index))
    : t.capture.behaviour_semantic(index: index, label: breedingLabel(index));

String behaviourSemantic(int index) => _semantic(index);
