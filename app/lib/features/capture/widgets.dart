import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';

class UpperCaseTextField extends StatefulWidget {
  const UpperCaseTextField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.qaKey,
    this.errorText,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final String label;
  final String? qaKey;
  final String? errorText;

  @override
  State<UpperCaseTextField> createState() => _UpperCaseTextFieldState();
}

class _UpperCaseTextFieldState extends State<UpperCaseTextField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.value,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _changed(String text) {
    final upper = text.toUpperCase();
    if (upper != text) {
      _controller.value = TextEditingValue(
        text: upper,
        selection: TextSelection.collapsed(offset: upper.length),
      );
    }
    widget.onChanged(upper);
  }

  @override
  Widget build(BuildContext context) {
    return SbTextField(
      controller: _controller,
      label: widget.label,
      mono: true,
      qaKey: widget.qaKey,
      errorText: widget.errorText,
      keyboardType: TextInputType.visiblePassword,
      onChanged: _changed,
    );
  }
}

class RepeatLastButton extends StatelessWidget {
  const RepeatLastButton({
    super.key,
    required this.label,
    required this.semanticLabel,
    required this.onTap,
    required this.qaKey,
  });

  final String label;
  final String semanticLabel;
  final VoidCallback onTap;
  final String qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return sbQa(
      qaKey,
      SbPressable(
        onTap: onTap,
        haptic: true,
        radius: SbRadius.m,
        semanticLabel: semanticLabel,
        excludeChildSemantics: true,
        child: Container(
          constraints: BoxConstraints(minHeight: sb.target),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: c.primaryContainer,
            borderRadius: BorderRadius.circular(SbRadius.m),
            border: Border.all(color: c.primary, width: sb.borderWidth),
          ),
          child: Row(
            children: [
              Icon(Icons.history_rounded, size: 22, color: c.onPrimaryContainer),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: sb.text.label.copyWith(color: c.onPrimaryContainer),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> announce(BuildContext context, String message) {
  return SemanticsService.sendAnnouncement(
    View.of(context),
    message,
    Directionality.of(context),
  );
}
