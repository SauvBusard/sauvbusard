import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'nests_keys.dart';

const nestFormSections = [
  'essential',
  'sheet',
  'dates',
  'laying',
  'chicks',
  'protection',
  'adults',
  'farmer',
  'remarks',
];

String nestFormJumpLabel(String section) => switch (section) {
      'essential' => t.nests.jump.essential,
      'sheet' => t.nests.jump.sheet,
      'dates' => t.nests.jump.dates,
      'laying' => t.nests.jump.laying,
      'chicks' => t.nests.jump.chicks,
      'protection' => t.nests.jump.protection,
      'adults' => t.nests.jump.adults,
      'farmer' => t.nests.jump.farmer,
      _ => t.nests.jump.remarks,
    };

String nestFormSectionTitle(String section) => switch (section) {
      'essential' => t.nests.form_ui.sections.essential,
      'sheet' => t.nests.form_ui.sections.sheet,
      'dates' => t.nests.form_ui.sections.dates,
      'laying' => t.nests.form_ui.sections.laying,
      'chicks' => t.nests.form_ui.sections.chicks,
      'protection' => t.nests.form_ui.sections.protection,
      'adults' => t.nests.form_ui.sections.adults,
      'farmer' => t.nests.form_ui.sections.farmer,
      _ => t.nests.form_ui.sections.remarks,
    };

class NestJumpBar extends StatefulWidget {
  const NestJumpBar({super.key, required this.active, required this.onJump});

  final String active;
  final ValueChanged<String> onJump;

  @override
  State<NestJumpBar> createState() => _NestJumpBarState();
}

class _NestJumpBarState extends State<NestJumpBar> {
  final _keys = {for (final s in nestFormSections) s: GlobalKey()};

  @override
  void didUpdateWidget(NestJumpBar old) {
    super.didUpdateWidget(old);
    if (old.active == widget.active) return;
    final context = _keys[widget.active]?.currentContext;
    if (context == null) return;
    Scrollable.ensureVisible(
      context,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 180),
      alignment: 0.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Semantics(
      container: true,
      label: t.nests.jump.label,
      child: Container(
        decoration: BoxDecoration(
          color: c.surface,
          border: Border(
            bottom: BorderSide(
              color: sb.isSun ? c.lineStrong : c.line,
              width: sb.borderWidth,
            ),
          ),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 6),
          child: Row(
            children: [
              for (final s in nestFormSections) ...[
                if (s != nestFormSections.first) const SizedBox(width: 8),
                _JumpChip(
                  key: _keys[s],
                  label: nestFormJumpLabel(s),
                  selected: s == widget.active,
                  qaKey: NestsKeys.formJump(s),
                  onTap: () => widget.onJump(s),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _JumpChip extends StatelessWidget {
  const _JumpChip({
    super.key,
    required this.label,
    required this.selected,
    required this.qaKey,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final String qaKey;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final fg = selected ? c.onSelected : c.ink;
    return sbQa(
      qaKey,
      SbPressable(
        onTap: onTap,
        selected: selected,
        radius: 24,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: Container(
          constraints: BoxConstraints(minHeight: sb.target, minWidth: sb.target),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.selected : c.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected ? c.selected : c.lineStrong,
              width: sb.borderWidth,
            ),
          ),
          child: Text(label, style: sb.text.label.copyWith(color: fg)),
        ),
      ),
    );
  }
}
