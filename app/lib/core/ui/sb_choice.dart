import 'package:material_ui/material_ui.dart';

import 'sb_base.dart';
import 'sb_icon_data.dart';
import 'sb_theme.dart';
import 'tokens.dart';

class SbChoice<T> {
  const SbChoice({
    required this.value,
    required this.label,
    this.short,
    this.icon,
    this.iconColor,
    this.semanticLabel,
    this.code,
    this.enabled = true,
  });

  final T value;
  final String label;
  final String? short;
  final SbIconData? icon;
  final Color? iconColor;
  final String? semanticLabel;
  final String? code;
  final bool enabled;
}

BoxDecoration _choiceDecoration(
  SbTheme sb,
  bool selected,
  bool enabled,
  double radius, {
  bool isDefault = false,
}) {
  final c = sb.colors;
  if (selected && isDefault) {
    return BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: sb.isSun ? c.ink : c.primary, width: sb.isSun ? 3 : 2),
    );
  }
  if (selected) {
    return BoxDecoration(
      color: c.selected,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: sb.isSun ? c.lineStrong : c.primary, width: sb.isSun ? 3 : 2),
    );
  }
  return BoxDecoration(
    color: enabled ? c.surface : c.surfaceSunken,
    borderRadius: BorderRadius.circular(radius),
    border: Border.all(color: enabled ? c.lineStrong : c.line, width: sb.borderWidth),
  );
}

const sbSelectedBadgeKey = ValueKey<String>('sb.selected_badge');
const sbDefaultBadgeKey = ValueKey<String>('sb.default_badge');

String? _defaultSemantic(String label, bool active, String? defaultLabel) =>
    active && defaultLabel != null ? '$label, $defaultLabel' : label;

class _SelectedBadge extends StatelessWidget {
  const _SelectedBadge({this.top = -5, this.right = -5, this.isDefault = false});

  final double top;
  final double right;
  final bool isDefault;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final accent = isDefault ? (sb.isSun ? c.ink : c.primary) : c.selected;
    final fill = isDefault ? c.surface : c.onSelected;
    return Positioned(
      top: top,
      right: right,
      child: IgnorePointer(
        child: Container(
          key: isDefault ? sbDefaultBadgeKey : sbSelectedBadgeKey,
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: fill,
            shape: BoxShape.circle,
            border: Border.all(color: accent, width: 2),
          ),
          child: Icon(Icons.check_rounded, size: 12, color: accent),
        ),
      ),
    );
  }
}

class SbChoiceTiles<T> extends StatefulWidget {
  const SbChoiceTiles({
    super.key,
    required this.choices,
    required this.value,
    required this.onChanged,
    this.moreChoices = const [],
    this.moreLabel,
    this.groupLabel,
    this.qaKey,
    this.columns = 2,
    this.moreQaKey,
    this.isDefault = false,
    this.defaultLabel,
  });

  final List<SbChoice<T>> choices;
  final List<SbChoice<T>> moreChoices;
  final T? value;
  final ValueChanged<T> onChanged;
  final String? moreLabel;
  final String? moreQaKey;
  final String? groupLabel;
  final String? qaKey;
  final int columns;
  final bool isDefault;
  final String? defaultLabel;

  @override
  State<SbChoiceTiles<T>> createState() => _SbChoiceTilesState<T>();
}

class _SbChoiceTilesState<T> extends State<SbChoiceTiles<T>> {
  bool _expanded = false;

  bool get _selectedInMore => widget.moreChoices.any((o) => o.value == widget.value);

  bool _wordsFit(BuildContext context, double width, bool compact) {
    final sb = context.sb;
    final all = [...widget.choices, ...widget.moreChoices];
    final iconSpace = all.any((o) => o.icon != null) ? (compact ? 30.0 : 42.0) : 0.0;
    final available = (width - 8 * (widget.columns - 1)) / widget.columns -
        2 * (compact ? 8 : 12) -
        2 * sb.borderWidth -
        iconSpace;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    for (final choice in all) {
      for (final word in choice.label.split(RegExp(r'[\s-]+'))) {
        final painter = TextPainter(
          text: TextSpan(text: word, style: sb.text.label),
          textDirection: direction,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        final fits = painter.width <= available;
        painter.dispose();
        if (!fits) return false;
      }
      final block = TextPainter(
        text: TextSpan(text: choice.label, style: sb.text.label),
        textDirection: direction,
        textScaler: scaler,
      )..layout(maxWidth: available > 0 ? available : 0);
      final lines = block.computeLineMetrics().length;
      block.dispose();
      if (lines > 3) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) => _build(context, constraints.maxWidth));
  }

  Widget _build(BuildContext context, double width) {
    final sb = context.sb;
    final scale = sbTextScale(context);
    final compact = scale > 1.5;
    final columns = scale > 2.5 || (widget.columns > 1 && !_wordsFit(context, width, compact))
        ? 1
        : widget.columns;
    final showMore = _expanded || _selectedInMore;
    final all = [...widget.choices, if (showMore) ...widget.moreChoices];
    final rows = <Widget>[];
    for (var i = 0; i < all.length; i += columns) {
      final chunk = all.sublist(i, (i + columns).clamp(0, all.length));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: 8),
                Expanded(
                  child: j < chunk.length
                      ? _tile(context, chunk[j], compact)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final hasMore = widget.moreChoices.isNotEmpty && !showMore;
    return Semantics(
      container: true,
      label: widget.groupLabel,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 8), rows[i]],
          if (hasMore && widget.moreLabel != null)
            sbQa(
              widget.moreQaKey,
              SbPressable(
                onTap: () => setState(() => _expanded = true),
                haptic: true,
                semanticLabel: widget.moreLabel,
                excludeChildSemantics: true,
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: sb.target),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 20, color: sb.colors.primary),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              widget.moreLabel!,
                              style: sb.text.label.copyWith(color: sb.colors.primary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tile(BuildContext context, SbChoice<T> choice, bool compact) {
    final sb = context.sb;
    final c = sb.colors;
    final selected = choice.value == widget.value;
    final asDefault = selected && widget.isDefault;
    final fg = selected && !asDefault ? c.onSelected : c.ink;
    final tile = SbPressable(
      onTap: choice.enabled ? () => widget.onChanged(choice.value) : null,
      haptic: true,
      selected: selected,
      inGroup: true,
      radius: SbRadius.m,
      semanticLabel: _defaultSemantic(
        choice.semanticLabel ?? choice.label,
        asDefault,
        widget.defaultLabel,
      ),
      excludeChildSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: compact ? 56 : (sb.isSun ? 72 : 64)),
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 8),
        decoration: _choiceDecoration(
          sb,
          selected,
          choice.enabled,
          SbRadius.m,
          isDefault: asDefault,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Row(
              children: [
                if (choice.icon != null) ...[
                  SbIcon(
                    choice.icon!,
                    size: compact ? 24 : 32,
                    color: selected && !asDefault ? c.onSelected : (choice.iconColor ?? c.ink),
                  ),
                  SizedBox(width: compact ? 6 : 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        choice.label,
                        style: sb.text.label.copyWith(color: choice.enabled ? fg : c.inkMuted),
                      ),
                      if (choice.short != null)
                        Text(
                          choice.short!,
                          style: sb.text.caption.copyWith(
                            color: selected && !asDefault ? c.onSelected : c.inkMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (selected) _SelectedBadge(top: -13, right: -19, isDefault: asDefault),
          ],
        ),
      ),
    );
    return sbQa(
      widget.qaKey == null ? null : '${widget.qaKey}.option.${choice.code ?? choice.value}',
      tile,
    );
  }
}

class SbSegmented<T> extends StatelessWidget {
  const SbSegmented({
    super.key,
    required this.choices,
    required this.value,
    required this.onChanged,
    this.perRow,
    this.groupLabel,
    this.qaKey,
    this.optionQaKey,
    this.isDefault = false,
    this.defaultLabel,
  });

  final List<SbChoice<T>> choices;
  final T? value;
  final ValueChanged<T> onChanged;
  final int? perRow;
  final String? groupLabel;
  final String? qaKey;
  final String Function(SbChoice<T> choice)? optionQaKey;
  final bool isDefault;
  final String? defaultLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final scale = sbTextScale(context);
    var columns = perRow ?? (choices.length <= 4 ? choices.length : 3);
    if (scale >= 1.8) {
      columns = 1;
    } else if (scale >= 1.3 && columns > 2) {
      columns = 2;
    }
    final rows = <Widget>[];
    for (var i = 0; i < choices.length; i += columns) {
      final chunk = choices.sublist(i, (i + columns).clamp(0, choices.length));
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) const SizedBox(width: 4),
                Expanded(
                  child: j < chunk.length ? _segment(context, chunk[j]) : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      label: groupLabel,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: c.surfaceSunken,
          borderRadius: BorderRadius.circular(SbRadius.m),
          border: sb.isSun ? Border.all(color: c.lineStrong, width: 2) : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              if (i > 0) const SizedBox(height: 4),
              rows[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _segment(BuildContext context, SbChoice<T> choice) {
    final sb = context.sb;
    final c = sb.colors;
    final selected = choice.value == value;
    final asDefault = selected && isDefault;
    final fg = !choice.enabled ? c.inkMuted : (selected && !asDefault ? c.onSelected : c.ink);
    final segment = SbPressable(
      onTap: choice.enabled ? () => onChanged(choice.value) : null,
      haptic: true,
      selected: selected,
      inGroup: true,
      radius: SbRadius.s,
      semanticLabel: _defaultSemantic(
        choice.semanticLabel ?? choice.label,
        asDefault,
        defaultLabel,
      ),
      excludeChildSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: sb.target),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: selected
            ? _choiceDecoration(sb, true, true, SbRadius.s, isDefault: asDefault)
            : BoxDecoration(
                color: c.surface,
                borderRadius: BorderRadius.circular(SbRadius.s),
                border: Border.all(color: c.lineStrong, width: sb.borderWidth),
              ),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (choice.icon != null) ...[
                  SbIcon(choice.icon!, size: 20, color: fg),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      choice.short ?? choice.label,
                      maxLines: 1,
                      style: sb.text.label.copyWith(color: fg),
                    ),
                  ),
                ),
              ],
            ),
            if (selected) _SelectedBadge(top: -11, right: -19, isDefault: asDefault),
          ],
        ),
      ),
    );
    return sbQa(
      optionQaKey != null
          ? optionQaKey!(choice)
          : (qaKey == null ? null : '$qaKey.option.${choice.code ?? choice.value}'),
      segment,
    );
  }
}

class SbIndexPicker extends StatelessWidget {
  const SbIndexPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.sensitiveFrom = 3,
    this.description,
    this.semanticLabelFor,
    this.qaKey,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int sensitiveFrom;
  final String? description;
  final String Function(int index)? semanticLabelFor;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final scale = sbTextScale(context);
    final perRow = scale >= 1.5 ? 4 : 5;
    final rows = <Widget>[];
    for (var i = 0; i < 10; i += perRow) {
      final end = (i + perRow).clamp(0, 10);
      rows.add(
        Row(
          children: [
            for (var j = 0; j < perRow; j++) ...[
              if (j > 0) const SizedBox(width: 8),
              Expanded(child: i + j < end ? _chip(context, i + j) : const SizedBox.shrink()),
            ],
          ],
        ),
      );
    }
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 8), rows[i]],
          if (description != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(description!, style: sb.text.bodySmall.copyWith(color: c.inkMuted)),
            ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, int index) {
    final sb = context.sb;
    final c = sb.colors;
    final selected = index == value;
    final sensitive = index >= sensitiveFrom;
    final fg = selected ? c.onSelected : c.ink;
    final chip = SbPressable(
      onTap: () => onChanged(index),
      haptic: true,
      selected: selected,
      inGroup: true,
      radius: SbRadius.s,
      semanticLabel: semanticLabelFor?.call(index) ?? '$index',
      excludeChildSemantics: true,
      child: Container(
        constraints: BoxConstraints(minHeight: sb.target, minWidth: 48),
        decoration: _choiceDecoration(sb, selected, true, SbRadius.s),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  index == 0 ? '\u2013' : '$index',
                  style: sb.text.label.copyWith(color: fg, fontWeight: FontWeight.w700),
                ),
                if (sensitive) ...[
                  const SizedBox(width: 2),
                  Icon(Icons.shield_outlined, size: 14, color: fg),
                ],
              ],
            ),
            if (selected) const _SelectedBadge(top: -6, right: -7),
          ],
        ),
      ),
    );
    return sbQa(qaKey == null ? null : '$qaKey.option.${index == 0 ? 'none' : index}', chip);
  }
}
