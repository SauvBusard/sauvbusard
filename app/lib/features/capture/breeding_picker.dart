import 'package:material_ui/material_ui.dart';

import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../glossary/glossary_data.dart';
import 'capture_keys.dart';

const nestBreedingIndices = <int>{6, 7, 8};

class BreedingPicker extends StatelessWidget {
  const BreedingPicker({
    super.key,
    required this.value,
    required this.onChanged,
    required this.qaKey,
    this.isDefault = false,
  });

  final bool isDefault;
  final int value;
  final ValueChanged<int> onChanged;
  final String qaKey;

  Future<void> _open(BuildContext context) async {
    final picked = await showBreedingSheet(
      context,
      selected: value,
      qaKey: qaKey,
    );
    if (picked != null) onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final help = breedingHelp(value);
    final field = SbPressable(
      onTap: () => _open(context),
      haptic: true,
      radius: SbRadius.m,
      semanticLabel:
          '${t.capture.behaviour} : ${behaviourSemantic(value)}${isDefault ? ', ${t.capture.default_value}' : ''}',
      excludeChildSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: sb.isSun ? 72 : 64),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(SbRadius.m),
          border: Border.all(
            color: isDefault ? (sb.isSun ? c.ink : c.primary) : c.lineStrong,
            width: isDefault ? (sb.isSun ? 3 : 2) : sb.borderWidth,
          ),
        ),
        child: Row(
          children: [
            SbIcon(
              sbBreedingIcon(value) ?? SbIcons.speciesUnknown,
              size: 28,
              color: c.ink,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    breedingLine(value),
                    style: sb.text.label.copyWith(color: c.ink),
                  ),
                  if (help.isNotEmpty)
                    Text(
                      help,
                      style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (isDefault) ...[
              Icon(
                Icons.check_circle_outline_rounded,
                size: 20,
                color: sb.isSun ? c.ink : c.primary,
              ),
              const SizedBox(width: 6),
            ],
            Icon(Icons.expand_more_rounded, size: 24, color: c.inkMuted),
          ],
        ),
      ),
    );
    return sbQa(qaKey, field);
  }
}

Future<int?> showBreedingSheet(
  BuildContext context, {
  required int selected,
  required String qaKey,
}) {
  return showSbSheet<int>(
    context: context,
    title: t.capture.behaviour_sheet_title,
    builder: (sheet) {
      final sb = sheet.sb;
      return sbQa(
        CaptureKeys.behaviourSheet,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final group in breedingGroupIds) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: Semantics(
                  header: true,
                  child: Text(
                    breedingGroupLabel(group),
                    style: sb.text.label.copyWith(color: sb.colors.inkMuted),
                  ),
                ),
              ),
              for (final index in codes.breedingIndices)
                if (breedingGroupOf(index) == group &&
                    (!nestBreedingIndices.contains(index) || index == selected))
                  _Row(
                    index: index,
                    selected: index == selected,
                    qaKey: qaKey,
                    onTap: () => Navigator.of(sheet).pop(index),
                  ),
            ],
          ],
        ),
      );
    },
  );
}

String behaviourSemantic(int index) => index >= codes.sensitiveBreedingIndex
    ? t.capture.behaviour_semantic_sensitive(
        index: index,
        label: breedingLabel(index),
        group: breedingGroupLabel(breedingGroupOf(index)).toLowerCase(),
      )
    : t.capture.behaviour_semantic(index: index, label: breedingLabel(index));

class _Row extends StatelessWidget {
  const _Row({
    required this.index,
    required this.selected,
    required this.qaKey,
    required this.onTap,
  });

  final int index;
  final bool selected;
  final String qaKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final fg = selected ? c.onSelected : c.ink;
    final muted = selected ? c.onSelected : c.inkMuted;
    final row = SbPressable(
      onTap: onTap,
      haptic: true,
      selected: selected,
      inGroup: true,
      radius: SbRadius.m,
      semanticLabel: behaviourSemantic(index),
      excludeChildSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: sb.isSun ? 64 : 56),
        margin: const EdgeInsets.only(bottom: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.selected : c.surface,
          borderRadius: BorderRadius.circular(SbRadius.m),
          border: Border.all(
            color: selected
                ? (sb.isSun ? c.lineStrong : c.primary)
                : c.lineStrong,
            width: selected ? (sb.isSun ? 3 : 2) : sb.borderWidth,
          ),
        ),
        child: Row(
          children: [
            SbIcon(
              sbBreedingIcon(index) ?? SbIcons.speciesUnknown,
              size: 28,
              color: fg,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                breedingLabel(index),
                style: sb.text.label.copyWith(color: fg),
              ),
            ),
            const SizedBox(width: 8),
            if (index >= codes.sensitiveBreedingIndex)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Icon(
                  Icons.egg_alt_rounded,
                  size: 18,
                  color: muted,
                  semanticLabel: breedingGroupLabel(breedingGroupOf(index)),
                ),
              ),
            Text('$index', style: sb.text.caption.copyWith(color: muted)),
            if (selected)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Icon(Icons.check_rounded, size: 20, color: fg),
              ),
          ],
        ),
      ),
    );
    return sbQa('$qaKey.option.${index == 0 ? 'none' : index}', row);
  }
}
