import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../glossary/field_help.dart';
import '../glossary/glossary_data.dart';

class FormText extends StatefulWidget {
  const FormText({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.number = false,
    this.maxLines = 1,
    this.mono = false,
    this.helper,
    this.errorText,
    this.helpId,
    this.upperCase = false,
  });

  final String qaKey;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? helpId;
  final bool number;
  final int maxLines;
  final bool mono;
  final bool upperCase;
  final String? helper;
  final String? errorText;

  @override
  State<FormText> createState() => _FormTextState();
}

class _FormTextState extends State<FormText> {
  late final _controller = TextEditingController(text: widget.value);
  var _typed = false;

  @override
  void didUpdateWidget(FormText old) {
    super.didUpdateWidget(old);
    final typed = _typed;
    _typed = false;
    final v = widget.value;
    if (typed || v == old.value || v == _controller.text) return;
    _controller.value = TextEditingValue(
      text: v,
      selection: TextSelection.collapsed(offset: v.length),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return withFieldHelp(
      qaKey: w.qaKey,
      helpId: w.helpId,
      child: _field(w),
    );
  }

  Widget _field(FormText w) {
    return SbTextField(
      qaKey: w.qaKey,
      label: w.label,
      controller: _controller,
      helper: w.helper,
      errorText: w.errorText,
      mono: w.mono,
      minLines: w.maxLines > 1 ? 3 : 1,
      maxLines: w.maxLines > 1 ? null : 1,
      keyboardType: w.number
          ? TextInputType.number
          : (w.maxLines > 1 ? TextInputType.multiline : TextInputType.text),
      inputFormatters: w.number
          ? [FilteringTextInputFormatter.digitsOnly]
          : w.upperCase
          ? [
              TextInputFormatter.withFunction(
                (_, next) => next.copyWith(text: next.text.toUpperCase()),
              ),
            ]
          : null,
      onChanged: (v) {
        _typed = true;
        w.onChanged(v);
      },
    );
  }
}

class FormDate extends ConsumerWidget {
  const FormDate({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.helpId,
    this.allowFuture = true,
    this.isDefault = false,
    this.errorText,
  });

  final String qaKey;
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String? helpId;
  final bool allowFuture;
  final bool isDefault;
  final String? errorText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return withFieldHelp(qaKey: qaKey, helpId: helpId, child: _picker(context, ref));
  }

  Widget _picker(BuildContext context, WidgetRef ref) {
    final parsed = SbFormat.parseIsoDate(value);
    return SbPickerField(
      qaKey: qaKey,
      label: label,
      value: parsed == null
          ? null
          : isDefault
              ? '${SbFormat.date(parsed)} (${t.capture.default_value})'
              : SbFormat.date(parsed),
      errorText: errorText,
      placeholder: t.nests.form_ui.date_unset,
      leading: const Icon(Icons.event_rounded),
      clearLabel: t.nests.fields.date_clear,
      onClear: () => onChanged(null),
      onTap: () async {
        final now = ref.read(clockProvider).now();
        final today = DateTime(now.year, now.month, now.day);
        final last = allowFuture ? DateTime(now.year + 2, 12, 31) : today;
        final start = parsed ?? today;
        final picked = await showDatePicker(
          context: context,
          initialDate: start.isAfter(last) ? last : start,
          firstDate: DateTime(1990),
          lastDate: last,
          helpText: label,
        );
        if (picked != null) onChanged(SbFormat.isoDate(picked));
      },
    );
  }
}

class FormSwitch extends StatelessWidget {
  const FormSwitch({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.helpId,
  });

  final String qaKey;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final String? helpId;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final row = Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: sb.colors.surface,
        borderRadius: BorderRadius.circular(SbRadius.s),
        border: Border.all(color: sb.colors.lineStrong, width: sb.borderWidth),
      ),
      child: SbListRow(
        qaKey: qaKey,
        title: label,
        switchValue: value,
        onSwitch: onChanged,
        semanticLabel: label,
      ),
    );
    return withFieldHelp(
      qaKey: qaKey,
      helpId: helpId,
      alignment: CrossAxisAlignment.center,
      child: row,
    );
  }
}

class FormCount extends StatelessWidget {
  const FormCount({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.max = 999,
    this.warning,
    this.helpId,
  });

  final String qaKey;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final int max;
  final String? warning;
  final String? helpId;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final stepper = SbStepper(
      qaKey: qaKey,
      compact: true,
      label: label,
      max: max,
      value: int.tryParse(value.trim()),
      incrementLabel: t.nests.form_ui.increase(field: label),
      decrementLabel: t.nests.form_ui.decrease(field: label),
      onChanged: (v) => onChanged('$v'),
      onCleared: () => onChanged(''),
    );
    final help = helpId;
    final helpButton = help == null
        ? null
        : FieldHelpButton(qaKey: qaKey, fieldId: help);
    final text = Text(label, style: sb.text.label.copyWith(color: sb.colors.ink));
    final Widget line = sbTextScale(context) > 1.4
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (helpButton == null)
                text
              else
                Row(
                  children: [Expanded(child: text), helpButton],
                ),
              const SizedBox(height: 4),
              stepper,
            ],
          )
        : Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 12),
              stepper,
              ?helpButton,
            ],
          );
    final note = warning;
    if (note == null && help == null) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line,
        if (help != null) FieldHelpText(fieldId: help),
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: FormWarning(qaKey: '$qaKey.warning', message: note),
          ),
      ],
    );
  }
}

class FormWarning extends StatelessWidget {
  const FormWarning({super.key, required this.qaKey, required this.message});

  final String qaKey;
  final String message;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return sbQa(
      qaKey,
      Semantics(
        liveRegion: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: c.warningContainer,
            borderRadius: BorderRadius.circular(SbRadius.s),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, size: 20, color: c.warning),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: sb.text.bodySmall.copyWith(color: c.onWarningContainer),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class FormPick<T> extends StatelessWidget {
  const FormPick({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
    this.emptyLabel,
    this.helpId,
    this.isDefault = false,
  });

  final bool isDefault;
  final String qaKey;
  final String label;
  final T value;
  final List<SbOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool enabled;
  final String? emptyLabel;
  final String? helpId;

  @override
  Widget build(BuildContext context) {
    SbOption<T>? current;
    for (final o in options) {
      if (o.value == value) current = o;
    }
    final unset = current == null || current.code == 'none';
    return withFieldHelp(
      qaKey: qaKey,
      helpId: helpId,
      child: _picker(context, current, unset),
    );
  }

  Widget _picker(BuildContext context, SbOption<T>? current, bool unset) {
    return SbPickerField(
      qaKey: qaKey,
      label: label,
      enabled: enabled,
      value: unset
          ? null
          : isDefault
          ? '${current!.label} (${t.capture.default_value})'
          : current!.label,
      placeholder: emptyLabel ?? t.nests.form_ui.date_unset,
      onTap: () async {
        final picked = await showSbOptionSheet<T>(
          context: context,
          title: label,
          options: options,
          selected: value,
          qaKey: qaKey,
          searchHint: t.nests.form_ui.search,
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

class FormChoice<T> extends StatelessWidget {
  const FormChoice({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.perRow,
    this.tiles = false,
    this.helpId,
    this.isDefault = false,
    this.moreChoices = const [],
    this.moreLabel,
    this.moreQaKey,
  });

  final List<SbChoice<T>> moreChoices;
  final String? moreLabel;
  final String? moreQaKey;
  final String qaKey;
  final String label;
  final T value;
  final List<SbChoice<T>> choices;
  final ValueChanged<T> onChanged;
  final int? perRow;
  final bool tiles;
  final String? helpId;
  final bool isDefault;

  @override
  Widget build(BuildContext context) {
    String? current;
    for (final c in [...choices, ...moreChoices]) {
      if (c.value == value) current = c.label;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbGroupHeader(
          qaKey: qaKey,
          label: label,
          value: current,
          onHelp: helpId == null ? null : () => showFieldHelp(context, helpId!),
          helpLabel: helpId == null
              ? null
              : t.glossary.help_button(field: glossaryFieldLabel(helpId!)),
        ),
        const SizedBox(height: 4),
        if (tiles)
          SbChoiceTiles<T>(
            qaKey: qaKey,
            groupLabel: label,
            choices: choices,
            moreChoices: moreChoices,
            moreLabel: moreLabel,
            moreQaKey: moreQaKey,
            value: value,
            columns: perRow ?? 2,
            onChanged: onChanged,
            isDefault: isDefault,
            defaultLabel: t.capture.default_value,
          )
        else
          SbSegmented<T>(
            qaKey: qaKey,
            groupLabel: label,
            choices: choices,
            value: value,
            perRow: perRow,
            onChanged: onChanged,
            isDefault: isDefault,
            defaultLabel: t.capture.default_value,
          ),
        if (helpId != null) FieldHelpText(fieldId: helpId!),
      ],
    );
  }
}

class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.sectionKey,
    required this.title,
    required this.children,
  });

  final GlobalKey sectionKey;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Column(
      key: sectionKey,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 28),
        Semantics(
          header: true,
          child: Text(title, style: sb.text.title),
        ),
        const SizedBox(height: 4),
        Divider(color: sb.isSun ? sb.colors.lineStrong : sb.colors.line, height: 16),
        const SizedBox(height: 4),
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(height: 16),
          children[i],
        ],
      ],
    );
  }
}

Widget withFieldHelp({
  required String qaKey,
  required String? helpId,
  required Widget child,
  CrossAxisAlignment alignment = CrossAxisAlignment.end,
}) {
  if (helpId == null) return child;
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        crossAxisAlignment: alignment,
        children: [
          Expanded(child: child),
          FieldHelpButton(qaKey: qaKey, fieldId: helpId),
        ],
      ),
      FieldHelpText(fieldId: helpId),
    ],
  );
}
