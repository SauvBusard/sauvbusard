import 'package:material_ui/material_ui.dart';

import '../qa/qa_id.dart';
import 'sb_base.dart';
import 'sb_theme.dart';

class SbFilterChip extends StatelessWidget {
  const SbFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
    this.qaKey,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final fg = selected ? c.onPrimaryContainer : c.ink;
    final chip = SbPressable(
      onTap: onTap,
      selected: selected,
      radius: sb.target / 2,
      haptic: true,
      semanticLabel: count == null ? label : '$label $count',
      excludeChildSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: sb.target),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? c.primaryContainer : c.surface,
          borderRadius: BorderRadius.circular(sb.target / 2),
          border: Border.all(
            color: selected ? c.primary : c.lineStrong,
            width: selected ? 2 : sb.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              Icon(Icons.check_rounded, size: 18, color: fg),
              const SizedBox(width: 6),
            ],
            Text(label, style: sb.text.labelSmall.copyWith(color: fg)),
            if (count != null) ...[
              const SizedBox(width: 6),
              Text(
                '$count',
                style: sb.text.labelSmall.copyWith(
                  color: selected ? fg : c.inkMuted,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return qaKey == null ? chip : QaId(qaKey!, child: chip);
  }
}
