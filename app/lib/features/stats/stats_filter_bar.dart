import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';

class StatsFilterChip extends StatelessWidget {
  const StatsFilterChip({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.active,
    required this.onTap,
  });

  final String qaKey;
  final String label;
  final String value;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final fg = active ? c.onPrimaryContainer : c.ink;
    final pill = Container(
      constraints: BoxConstraints(minHeight: sb.target - 8),
      padding: const EdgeInsets.only(left: 14, right: 8),
      decoration: BoxDecoration(
        color: active ? c.primaryContainer : c.surface,
        borderRadius: BorderRadius.circular(SbRadius.full),
        border: Border.all(
          color: active ? c.primary : c.lineStrong,
          width: sb.borderWidth,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: sb.text.label.copyWith(color: fg),
            ),
          ),
          Icon(Icons.expand_more_rounded, size: 22, color: fg),
        ],
      ),
    );
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: onTap,
        radius: SbRadius.full,
        semanticLabel: '$label : $value',
        excludeChildSemantics: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sb.target),
          child: Center(widthFactor: 1, heightFactor: 1, child: pill),
        ),
      ),
    );
  }
}
