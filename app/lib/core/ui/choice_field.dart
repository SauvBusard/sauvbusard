import 'package:material_ui/material_ui.dart';

import '../qa/qa_id.dart';

class ChoiceOption<T> {
  const ChoiceOption({required this.value, required this.label, this.code});

  final T value;
  final String label;
  final String? code;
}

class ChoiceField<T> extends StatelessWidget {
  const ChoiceField({
    super.key,
    required this.qaKey,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
  });

  final String qaKey;
  final String label;
  final T value;
  final List<ChoiceOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool enabled;

  String get _currentLabel {
    for (final option in options) {
      if (option.value == value) return option.label;
    }
    return '';
  }

  Future<void> _open(BuildContext context) async {
    final chosen = await showModalBottomSheet<ChoiceOption<T>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final option in options)
                  QaId(
                    '$qaKey.option.${option.code ?? option.value}',
                    child: ListTile(
                      title: Text(option.label),
                      selected: option.value == value,
                      trailing:
                          option.value == value ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.of(sheetContext).pop(option),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
    if (chosen != null) onChanged(chosen.value);
  }

  @override
  Widget build(BuildContext context) {
    return QaId(
      qaKey,
      child: InkWell(
        onTap: enabled ? () => _open(context) : null,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.arrow_drop_down),
            enabled: enabled,
          ),
          child: Text(_currentLabel, overflow: TextOverflow.ellipsis),
        ),
      ),
    );
  }
}
