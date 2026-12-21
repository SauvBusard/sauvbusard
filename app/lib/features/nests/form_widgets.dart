import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';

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

class FormText extends StatelessWidget {
  const FormText({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.onChanged,
    this.number = false,
    this.maxLines = 1,
    this.upper = false,
  });

  final String qaKey;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final bool number;
  final int maxLines;
  final bool upper;

  @override
  Widget build(BuildContext context) {
    return QaId(
      qaKey,
      child: TextFormField(
        initialValue: value,
        keyboardType: number
            ? TextInputType.number
            : (maxLines > 1 ? TextInputType.multiline : TextInputType.text),
        textCapitalization:
            upper ? TextCapitalization.characters : TextCapitalization.none,
        inputFormatters: number ? [FilteringTextInputFormatter.digitsOnly] : null,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: maxLines > 1,
        ),
        onChanged: onChanged,
      ),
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
  });

  final String qaKey;
  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return QaId(
      qaKey,
      child: InkWell(
        onTap: () async {
          final now = ref.read(clockProvider).now();
          final picked = await showDatePicker(
            context: context,
            initialDate: parseIsoDate(value) ?? now,
            firstDate: DateTime(1990),
            lastDate: DateTime(now.year + 2, 12, 31),
            initialEntryMode: DatePickerEntryMode.input,
            helpText: label,
          );
          if (picked != null) onChanged(isoDate(picked));
        },
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: value == null
                ? const Icon(Icons.event)
                : IconButton(
                    tooltip: t.nests.fields.date_clear,
                    icon: const Icon(Icons.clear),
                    onPressed: () => onChanged(null),
                  ),
          ),
          child: Text(formatIsoDate(value)),
        ),
      ),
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
  });

  final String qaKey;
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return QaId(
      qaKey,
      child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(label),
        value: value,
        onChanged: onChanged,
      ),
    );
  }
}

class FormSection extends StatelessWidget {
  const FormSection({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const Divider(),
        for (final child in children) ...[child, const SizedBox(height: 12)],
      ],
    );
  }
}
