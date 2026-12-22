import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'sb_base.dart';
import 'sb_theme.dart';
import 'tokens.dart';

enum SbButtonKind { filled, tonal, outline, text, danger, dangerOutline }

class SbButton extends StatelessWidget {
  const SbButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.kind = SbButtonKind.filled,
    this.leading,
    this.loading = false,
    this.expanded = false,
    this.semanticLabel,
    this.qaKey,
  });

  final String label;
  final VoidCallback? onPressed;
  final SbButtonKind kind;
  final Widget? leading;
  final bool loading;
  final bool expanded;
  final String? semanticLabel;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final enabled = onPressed != null && !loading;
    late Color bg;
    late Color fg;
    Color? border;
    switch (kind) {
      case SbButtonKind.filled:
        bg = c.primary;
        fg = c.onPrimary;
      case SbButtonKind.tonal:
        bg = c.primaryContainer;
        fg = c.onPrimaryContainer;
      case SbButtonKind.outline:
        bg = Colors.transparent;
        fg = c.primary;
        border = c.lineStrong;
      case SbButtonKind.text:
        bg = Colors.transparent;
        fg = c.primary;
      case SbButtonKind.danger:
        bg = c.danger;
        fg = c.onDanger;
      case SbButtonKind.dangerOutline:
        bg = Colors.transparent;
        fg = c.danger;
        border = c.danger;
    }
    if (!enabled && !loading) {
      bg =
          kind == SbButtonKind.outline ||
              kind == SbButtonKind.text ||
              kind == SbButtonKind.dangerOutline
          ? Colors.transparent
          : c.surfaceSunken;
      fg = c.inkMuted;
      border = border == null ? null : c.line;
    }
    final style = sb.text.label.copyWith(color: fg);
    final iconTheme = IconThemeData(color: fg, size: 20);
    final child = Container(
      constraints: BoxConstraints(minHeight: sb.target, minWidth: sb.target),
      padding: EdgeInsets.symmetric(horizontal: kind == SbButtonKind.text ? 12 : 20, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(SbRadius.s),
        border: border == null ? null : Border.all(color: border, width: sb.borderWidth),
      ),
      child: IconTheme(
        data: iconTheme,
        child: Row(
          mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (loading)
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
              )
            else
              ?leading,
            if (loading || leading != null) const SizedBox(width: 8),
            Flexible(
              child: Text(label, style: style, textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
    return sbQa(
      qaKey,
      SbPressable(
        onTap: enabled ? onPressed : null,
        radius: SbRadius.s,
        semanticLabel: semanticLabel ?? label,
        excludeChildSemantics: true,
        child: child,
      ),
    );
  }
}

class SbStickyActionBar extends StatelessWidget {
  const SbStickyActionBar({
    super.key,
    required this.primary,
    this.secondary,
    this.reason,
    this.reasonQaKey,
    this.onReasonTap,
  });

  final Widget primary;
  final Widget? secondary;
  final String? reason;
  final String? reasonQaKey;
  final VoidCallback? onReasonTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(
          top: BorderSide(color: sb.isSun ? c.lineStrong : c.line, width: sb.borderWidth),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(sb.margin, 12, sb.margin, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (reason != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: sbQa(
                    reasonQaKey,
                    GestureDetector(
                      onTap: onReasonTap,
                      child: Semantics(
                        liveRegion: true,
                        child: Text(reason!, style: sb.text.bodySmall.copyWith(color: c.danger)),
                      ),
                    ),
                  ),
                ),
              if (secondary == null)
                primary
              else
                Row(
                  children: [
                    Expanded(child: secondary!),
                    const SizedBox(width: 12),
                    Expanded(child: primary),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class SbGroupHeader extends StatelessWidget {
  const SbGroupHeader({
    super.key,
    required this.label,
    this.value,
    this.qaKey,
    this.onHelp,
    this.helpLabel,
  });

  final String label;
  final String? value;
  final String? qaKey;
  final VoidCallback? onHelp;
  final String? helpLabel;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final text = Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: label,
            style: sb.text.label.copyWith(color: sb.colors.inkMuted),
          ),
          if (value != null && value!.isNotEmpty) ...[
            TextSpan(
              text: ' \u00B7 ',
              style: sb.text.label.copyWith(color: sb.colors.inkMuted),
            ),
            TextSpan(text: value, style: sb.text.label),
          ],
        ],
      ),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        children: [
          Expanded(child: sbQa(qaKey, Semantics(header: true, child: text))),
          if (onHelp != null)
            sbQa(
              qaKey == null ? null : '$qaKey.help',
              SbPressable(
                onTap: onHelp,
                radius: 24,
                semanticLabel: helpLabel,
                excludeChildSemantics: true,
                child: SizedBox(
                  width: sb.target,
                  height: sb.target,
                  child: Center(
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: sb.colors.lineStrong, width: sb.borderWidth),
                      ),
                      child: Icon(Icons.question_mark_rounded, size: 18, color: sb.colors.ink),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class SbStepper extends StatefulWidget {
  const SbStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 0,
    this.max = 999,
    this.compact = false,
    this.label,
    this.incrementLabel,
    this.decrementLabel,
    this.errorText,
    this.qaKey,
    this.onCleared,
  });

  final int? value;
  final VoidCallback? onCleared;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final bool compact;
  final String? label;
  final String? incrementLabel;
  final String? decrementLabel;
  final String? errorText;
  final String? qaKey;

  @override
  State<SbStepper> createState() => _SbStepperState();
}

class _SbStepperState extends State<SbStepper> {
  late final TextEditingController _controller;
  late int? _value = widget.value;
  Timer? _hold;
  Timer? _repeat;
  bool _repeated = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _text(widget.value));
  }

  @override
  void didUpdateWidget(SbStepper old) {
    super.didUpdateWidget(old);
    _value = widget.value;
    if (int.tryParse(_controller.text) != widget.value) {
      _controller.text = _text(widget.value);
    }
  }

  @override
  void dispose() {
    _hold?.cancel();
    _repeat?.cancel();
    _controller.dispose();
    super.dispose();
  }

  static String _text(int? value) => value == null ? '' : '$value';

  void _step(int delta) {
    final current = _value;
    final next = (current == null ? (delta > 0 ? 1 : 0) : current + delta)
        .clamp(widget.min, widget.max);
    if (next != _value) {
      _value = next;
      widget.onChanged(next);
    }
  }

  void _down(int delta) {
    _repeated = false;
    _hold?.cancel();
    _repeat?.cancel();
    _hold = Timer(const Duration(milliseconds: 400), () {
      _repeated = true;
      _step(delta);
      _repeat = Timer.periodic(const Duration(milliseconds: 125), (_) => _step(delta));
    });
  }

  void _up() {
    _hold?.cancel();
    _repeat?.cancel();
  }

  Widget _button(BuildContext context, {required bool plus}) {
    final sb = context.sb;
    final size = widget.compact ? 40.0 : 56.0;
    final value = widget.value;
    final enabled =
        value == null || (plus ? value < widget.max : value > widget.min);
    final c = sb.colors;
    final label = plus ? widget.incrementLabel : widget.decrementLabel;
    return sbQa(
      widget.qaKey == null ? null : '${widget.qaKey}.${plus ? 'inc' : 'dec'}',
      Listener(
        onPointerDown: enabled ? (_) => _down(plus ? 1 : -1) : null,
        onPointerUp: (_) => _up(),
        onPointerCancel: (_) => _up(),
        child: SbPressable(
          onTap: enabled
              ? () {
                  if (!_repeated) _step(plus ? 1 : -1);
                }
              : null,
          radius: 40,
          semanticLabel: label,
          excludeChildSemantics: true,
          child: SizedBox(
            width: sb.target > size ? sb.target : size,
            height: sb.target > size ? sb.target : size,
            child: Center(
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: enabled ? c.primaryContainer : c.surfaceSunken,
                  border: Border.all(color: enabled ? c.primary : c.line, width: sb.borderWidth),
                ),
                child: Icon(
                  plus ? Icons.add_rounded : Icons.remove_rounded,
                  size: widget.compact ? 20 : 28,
                  color: enabled ? c.onPrimaryContainer : c.inkMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final valueStyle = widget.compact
        ? sb.text.titleSmall.copyWith(fontFeatures: const [FontFeature.tabularFigures()])
        : sb.text.metric;
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final field = SizedBox(
      width: (widget.compact ? 56 : 96) * scale,
      child: TextField(
        controller: _controller,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: valueStyle,
        decoration: InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: widget.compact ? 8 : 10),
          errorText: null,
          enabledBorder: widget.compact
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(SbRadius.s),
                  borderSide: BorderSide(
                    color: widget.errorText == null ? c.lineStrong : c.danger,
                    width: sb.borderWidth,
                  ),
                ),
          focusedBorder: widget.compact
              ? InputBorder.none
              : OutlineInputBorder(
                  borderRadius: BorderRadius.circular(SbRadius.s),
                  borderSide: BorderSide(color: c.focus, width: 2),
                ),
        ),
        onChanged: (text) {
          final parsed = int.tryParse(text);
          if (parsed != null) {
            widget.onChanged(parsed.clamp(widget.min, widget.max));
          } else if (text.isEmpty) {
            widget.onCleared?.call();
          }
        },
        onTapOutside: (_) {
          _controller.text = _text(widget.value);
          FocusManager.instance.primaryFocus?.unfocus();
        },
      ),
    );
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button(context, plus: false),
        SizedBox(width: widget.compact ? 4 : 12),
        sbQa(widget.qaKey, Semantics(label: widget.label, value: _text(widget.value), child: field)),
        SizedBox(width: widget.compact ? 4 : 12),
        _button(context, plus: true),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(fit: BoxFit.scaleDown, child: row),
        if (widget.errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(widget.errorText!, style: sb.text.caption.copyWith(color: c.danger)),
          ),
      ],
    );
  }
}

class SbTextField extends StatefulWidget {
  const SbTextField({
    super.key,
    this.controller,
    this.label,
    this.hint,
    this.helper,
    this.errorText,
    this.mono = false,
    this.obscure = false,
    this.showLabel,
    this.hideLabel,
    this.minLines = 1,
    this.maxLines,
    this.maxLength,
    this.counter = false,
    this.keyboardType,
    this.inputFormatters,
    this.textInputAction,
    this.autofillHints,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.suffix,
    this.qaKey,
    this.initialValue,
    this.focusNode,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helper;
  final String? errorText;
  final bool mono;
  final bool obscure;
  final String? showLabel;
  final String? hideLabel;
  final int minLines;
  final int? maxLines;
  final int? maxLength;
  final bool counter;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final Widget? suffix;
  final String? qaKey;
  final String? initialValue;
  final FocusNode? focusNode;

  @override
  State<SbTextField> createState() => _SbTextFieldState();
}

class _SbTextFieldState extends State<SbTextField> {
  late final TextEditingController _controller;
  late final bool _ownsController;
  bool _hidden = true;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? TextEditingController(text: widget.initialValue);
    _controller.addListener(_refresh);
  }

  void _refresh() {
    if (widget.counter && mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_refresh);
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final hasError = widget.errorText != null;
    final obscured = widget.obscure && _hidden;
    final style = (widget.mono ? sb.text.mono : sb.text.body);
    Widget? suffix = widget.suffix;
    if (widget.obscure) {
      suffix = SbPressable(
        onTap: () => setState(() => _hidden = !_hidden),
        radius: 24,
        semanticLabel: _hidden ? widget.showLabel : widget.hideLabel,
        excludeChildSemantics: true,
        child: SizedBox(
          width: sb.target,
          height: sb.target,
          child: Icon(
            _hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded,
            color: c.inkMuted,
          ),
        ),
      );
    }
    final field = TextField(
      controller: _controller,
      focusNode: widget.focusNode,
      enabled: widget.enabled,
      obscureText: obscured,
      style: style,
      minLines: obscured ? 1 : widget.minLines,
      maxLines: obscured ? 1 : (widget.maxLines ?? (widget.minLines > 1 ? null : 1)),
      maxLength: widget.maxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      textInputAction: widget.textInputAction,
      autofillHints: widget.autofillHints,
      onChanged: widget.onChanged,
      onSubmitted: widget.onSubmitted,
      decoration: InputDecoration(
        hintText: widget.hint,
        counterText: '',
        suffixIcon: suffix,
        suffixIconConstraints: BoxConstraints(minWidth: sb.target, minHeight: sb.target),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(SbRadius.s),
          borderSide: BorderSide(color: hasError ? c.danger : c.lineStrong, width: sb.borderWidth),
        ),
        fillColor: widget.enabled ? c.surface : c.surfaceSunken,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: sb.isSun ? 17 : 13),
      ),
    );
    final footer = <Widget>[
      if (hasError)
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1, right: 4),
                child: Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
              ),
              Expanded(
                child: sbQa(
                  widget.qaKey == null ? null : '${widget.qaKey}.error',
                  Text(widget.errorText!, style: sb.text.caption.copyWith(color: c.danger)),
                ),
              ),
            ],
          ),
        )
      else if (widget.helper != null)
        Expanded(
          child: Text(widget.helper!, style: sb.text.caption.copyWith(color: c.inkMuted)),
        )
      else
        const Spacer(),
      if (widget.counter && widget.maxLength != null)
        Padding(
          padding: const EdgeInsets.only(left: 8),
          child: Text(
            '${_controller.text.length}/${widget.maxLength}',
            style: sb.text.caption.copyWith(
              color: c.inkMuted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(widget.label!, style: sb.text.label.copyWith(color: c.ink)),
          ),
        sbQa(widget.qaKey, field),
        if (footer.length > 1 || hasError || widget.helper != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: footer),
          ),
      ],
    );
  }
}

class SbPickerField extends StatelessWidget {
  const SbPickerField({
    super.key,
    required this.onTap,
    this.label,
    this.value,
    this.placeholder,
    this.errorText,
    this.leading,
    this.onClear,
    this.clearLabel,
    this.enabled = true,
    this.qaKey,
  });

  final VoidCallback? onTap;
  final String? label;
  final String? value;
  final String? placeholder;
  final String? errorText;
  final Widget? leading;
  final VoidCallback? onClear;
  final String? clearLabel;
  final bool enabled;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final empty = value == null || value!.isEmpty;
    final hasError = errorText != null;
    final minHeight = sb.isSun ? 60.0 : 52.0;
    final field = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      decoration: BoxDecoration(
        color: enabled ? c.surface : c.surfaceSunken,
        borderRadius: BorderRadius.circular(SbRadius.s),
        border: Border.all(color: hasError ? c.danger : c.lineStrong, width: sb.borderWidth),
      ),
      child: Row(
        children: [
          Expanded(
            child: SbPressable(
              onTap: enabled ? onTap : null,
              radius: SbRadius.s,
              semanticLabel: [?label, empty ? placeholder : value].whereType<String>().join(', '),
              excludeChildSemantics: true,
              child: Container(
                constraints: BoxConstraints(minHeight: minHeight - 2 * sb.borderWidth),
                padding: const EdgeInsets.only(left: 16),
                child: Row(
                  children: [
                    if (leading != null) ...[
                      IconTheme(
                        data: IconThemeData(color: c.inkMuted, size: 20),
                        child: leading!,
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Text(
                          empty ? (placeholder ?? '') : value!,
                          style: empty
                              ? sb.text.body.copyWith(
                                  color: c.inkMuted,
                                  fontStyle: FontStyle.italic,
                                )
                              : sb.text.body,
                        ),
                      ),
                    ),
                    if (empty || onClear == null)
                      SizedBox(
                        width: 40,
                        height: sb.target,
                        child: Icon(Icons.expand_more_rounded, color: c.inkMuted),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!empty && onClear != null)
            sbQa(
              qaKey == null ? null : '$qaKey.clear',
              SbPressable(
                onTap: onClear,
                radius: 24,
                semanticLabel: clearLabel,
                excludeChildSemantics: true,
                child: SizedBox(
                  width: sb.target,
                  height: sb.target,
                  child: Icon(Icons.close_rounded, size: 20, color: c.inkMuted),
                ),
              ),
            ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(label!, style: sb.text.label),
          ),
        sbQa(qaKey, field),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1, right: 4),
                  child: Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
                ),
                Expanded(
                  child: Text(errorText!, style: sb.text.caption.copyWith(color: c.danger)),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
