import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../glossary/field_help.dart';
import '../glossary/glossary_data.dart';

final displayDate = DateFormat('dd/MM/yyyy');
final displayDateTime = DateFormat('dd/MM/yyyy HH:mm');
final _isoDate = DateFormat('yyyy-MM-dd');

String isoDate(DateTime d) => _isoDate.format(d);

DateTime? parseIsoDate(String? value) =>
    value == null ? null : DateTime.tryParse(value);

String formatIsoDate(String? value) {
  final parsed = parseIsoDate(value);
  return parsed == null ? t.nests.fields.not_set : displayDate.format(parsed);
}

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
  });

  final String qaKey;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final String? helpId;
  final bool number;
  final int maxLines;
  final bool mono;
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
      inputFormatters: w.number ? [FilteringTextInputFormatter.digitsOnly] : null,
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
  });

  final String qaKey;
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;
  final String? helpId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return withFieldHelp(qaKey: qaKey, helpId: helpId, child: _picker(context, ref));
  }

  Widget _picker(BuildContext context, WidgetRef ref) {
    final parsed = parseIsoDate(value);
    return SbPickerField(
      qaKey: qaKey,
      label: label,
      value: parsed == null ? null : displayDate.format(parsed),
      placeholder: t.nests.form_ui.date_unset,
      leading: const Icon(Icons.event_rounded),
      clearLabel: t.nests.fields.date_clear,
      onClear: () => onChanged(null),
      onTap: () async {
        final now = ref.read(clockProvider).now();
        final picked = await showDatePicker(
          context: context,
          initialDate: parsed ?? now,
          firstDate: DateTime(1990),
          lastDate: DateTime(now.year + 2, 12, 31),
          initialEntryMode: DatePickerEntryMode.input,
          helpText: label,
        );
        if (picked != null) onChanged(isoDate(picked));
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
    final help = helpId;
    if (help == null) return _line(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_line(context), FieldHelpText(fieldId: help)],
    );
  }

  Widget _line(BuildContext context) {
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
    final text = help == null
        ? Text(label, style: sb.text.body)
        : Row(
            children: [
              Flexible(child: Text(label, style: sb.text.body)),
              FieldHelpButton(qaKey: qaKey, fieldId: help),
            ],
          );
    final Widget line = sbTextScale(context) > 1.4
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [text, const SizedBox(height: 4), stepper],
          )
        : Row(
            children: [
              Expanded(child: text),
              const SizedBox(width: 12),
              stepper,
            ],
          );
    final note = warning;
    if (note == null) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        line,
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: sbQa(
            '$qaKey.warning',
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: sb.colors.warning),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(note, style: sb.text.caption.copyWith(color: sb.colors.ink)),
                ),
              ],
            ),
          ),
        ),
      ],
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
  });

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
      value: unset ? null : current!.label,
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
  });

  final String qaKey;
  final String label;
  final T value;
  final List<SbChoice<T>> choices;
  final ValueChanged<T> onChanged;
  final int? perRow;
  final bool tiles;
  final String? helpId;

  @override
  Widget build(BuildContext context) {
    String? current;
    for (final c in choices) {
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
            value: value,
            columns: perRow ?? 2,
            onChanged: onChanged,
          )
        else
          SbSegmented<T>(
            qaKey: qaKey,
            groupLabel: label,
            choices: choices,
            value: value,
            perRow: perRow,
            onChanged: onChanged,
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
