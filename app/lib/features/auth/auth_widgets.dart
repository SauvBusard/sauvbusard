import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'credential_rules.dart';

class AuthCheckRow extends StatelessWidget {
  const AuthCheckRow({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.qaKey,
    this.link,
    this.hint,
    this.color,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  final String? qaKey;
  final Widget? link;
  final String? hint;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final accent = color ?? c.primary;
    final box = AnimatedContainer(
      duration: sbDuration(context, 150),
      curve: Curves.easeOutCubic,
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: value ? accent : c.surface,
        borderRadius: BorderRadius.circular(SbRadius.xs),
        border: Border.all(
          color: value ? accent : c.lineStrong,
          width: sb.isSun ? 2 : 1.5,
        ),
      ),
      child: value
          ? Icon(Icons.check_rounded, size: 20, color: c.onPrimary)
          : null,
    );
    final row = sbQa(
      qaKey,
      SbPressable(
        onTap: () => onChanged(!value),
        toggled: value,
        semanticLabel: hint == null ? label : '$label. $hint',
        excludeChildSemantics: true,
        radius: SbRadius.s,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sb.target),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: sb.target,
                height: sb.target,
                child: Center(child: box),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: hint == null
                      ? Text(label, style: sb.text.body)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(label, style: sb.text.label),
                            const SizedBox(height: 2),
                            Text(
                              hint!,
                              style: sb.text.bodySmall.copyWith(
                                color: c.inkMuted,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row,
        if (link != null)
          Padding(
            padding: EdgeInsets.only(left: sb.target),
            child: link,
          ),
      ],
    );
  }
}

class AuthLink extends StatelessWidget {
  const AuthLink({
    super.key,
    required this.label,
    required this.onTap,
    this.qaKey,
  });

  final String label;
  final VoidCallback onTap;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Align(
      alignment: Alignment.centerLeft,
      child: sbQa(
        qaKey,
        SbPressable(
          onTap: onTap,
          semanticLabel: label,
          excludeChildSemantics: true,
          radius: SbRadius.xs,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: sb.target),
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      style: sb.text.label.copyWith(
                        color: sb.colors.primary,
                        decoration: TextDecoration.underline,
                        decorationColor: sb.colors.primary,
                      ),
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: sb.colors.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AuthErrorBox extends StatelessWidget {
  const AuthErrorBox({
    super.key,
    required this.message,
    this.qaKey = 'auth.error',
  });

  final String message;
  final String qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final colors = sbToneColors(sb, SbTone.danger);
    return Semantics(
      liveRegion: true,
      container: true,
      child: QaId(
        qaKey,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.bg,
            borderRadius: BorderRadius.circular(SbRadius.s),
            border: sb.isSun
                ? Border.all(color: sb.colors.danger, width: 2)
                : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline_rounded, size: 20, color: colors.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: sb.text.bodySmall.copyWith(color: colors.fg),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PasswordGauge extends StatelessWidget {
  const PasswordGauge({
    super.key,
    required this.length,
    this.showError = false,
    this.qaKey,
  });

  final int length;
  final bool showError;
  final String? qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final ok = length >= passwordMin && length <= passwordMax;
    final over = length > passwordMax;
    final message = ok
        ? t.auth.register.password_ok
        : over
        ? t.auth.register.password_max(n: length)
        : length == 0
        ? t.auth.register.password_hint
        : t.auth.register.password_left(n: passwordMin - length);
    final failed = showError && !ok && length > 0;
    final color = ok
        ? c.primary
        : failed
        ? c.danger
        : c.inkMuted;
    final bar = Row(
      children: [
        for (var i = 0; i < passwordMin; i++) ...[
          if (i > 0) const SizedBox(width: 3),
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: i < length ? (ok ? c.primary : c.warning) : c.line,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
        ],
      ],
    );
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ok)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Icon(Icons.check_rounded, size: 18, color: c.primary),
          ),
        if (failed)
          Padding(
            padding: const EdgeInsets.only(right: 4, top: 1),
            child: Icon(Icons.error_outline_rounded, size: 16, color: c.danger),
          ),
        Flexible(
          child: sbQa(
            qaKey,
            Text(message, style: sb.text.caption.copyWith(color: color)),
          ),
        ),
      ],
    );
    return Semantics(
      label: message,
      excludeSemantics: true,
      child: sbTextScale(context) > 1.3
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [bar, const SizedBox(height: 6), label],
            )
          : Row(
              children: [
                Expanded(child: bar),
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: label,
                ),
              ],
            ),
    );
  }
}

String formatRecoveryCode(String raw) {
  final clean = raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  final buffer = StringBuffer();
  for (var i = 0; i < clean.length && i < 12; i++) {
    if (i > 0 && i % 4 == 0) buffer.write('-');
    buffer.write(clean[i]);
  }
  return buffer.toString();
}

String normalizeRecoverCode(String raw) {
  final clean = raw.replaceAll(RegExp(r'[\s-]'), '');
  if (clean.length == 12) {
    return '${clean.substring(0, 4)}-${clean.substring(4, 8)}-${clean.substring(8)}'
        .toLowerCase();
  }
  if (clean.length == 10) {
    return '${clean.substring(0, 5)}-${clean.substring(5)}'.toUpperCase();
  }
  return raw.trim();
}

class AuthCodeField extends StatelessWidget {
  const AuthCodeField({
    super.key,
    required this.controller,
    required this.label,
    this.qaKey,
    this.errorText,
    this.keyboardType,
    this.formatters,
    this.fontSize = 28,
    this.letterSpacing = 8,
    this.autofillHints,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController controller;
  final String label;
  final String? qaKey;
  final String? errorText;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? formatters;
  final double fontSize;
  final double letterSpacing;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final hasError = errorText != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(label, style: sb.text.label),
        ),
        sbQa(
          qaKey,
          TextField(
            controller: controller,
            autofocus: autofocus,
            textAlign: TextAlign.center,
            keyboardType: keyboardType,
            inputFormatters: formatters,
            autofillHints: autofillHints,
            autocorrect: false,
            enableSuggestions: false,
            textInputAction: TextInputAction.done,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            style: sb.text.mono.copyWith(
              fontSize: fontSize,
              letterSpacing: letterSpacing,
              height: 1.3,
            ),
            decoration: InputDecoration(
              counterText: '',
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(SbRadius.s),
                borderSide: BorderSide(
                  color: hasError ? c.danger : c.lineStrong,
                  width: sb.borderWidth,
                ),
              ),
              fillColor: c.surface,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: sb.isSun ? 17 : 13,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class AuthHeadline extends StatelessWidget {
  const AuthHeadline(this.text, {super.key, this.textAlign});

  final String text;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Semantics(
        header: true,
        child: Text(
          text,
          textAlign: textAlign,
          style: context.sb.text.headline,
        ),
      ),
    );
  }
}
