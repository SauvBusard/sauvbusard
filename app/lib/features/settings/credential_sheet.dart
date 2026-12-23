import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_errors.dart';
import 'settings_page.dart';

class CredentialSheet<T> extends StatefulWidget {
  const CredentialSheet({
    super.key,
    required this.hint,
    required this.submitLabel,
    required this.onSubmit,
    required this.passwordKey,
    required this.submitKey,
    required this.errorKey,
    this.codeKey,
    this.dangerous = false,
  });

  final String hint;
  final String submitLabel;
  final Future<T> Function(String password, String? code) onSubmit;
  final String passwordKey;
  final String submitKey;
  final String errorKey;
  final String? codeKey;
  final bool dangerous;

  @override
  State<CredentialSheet<T>> createState() => _CredentialSheetState<T>();
}

class _CredentialSheetState<T> extends State<CredentialSheet<T>> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _needsCode => widget.codeKey != null;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _ready =>
      _password.text.isNotEmpty && (!_needsCode || _code.text.trim().isNotEmpty);

  Future<void> _submit() async {
    if (_busy || !_ready) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.onSubmit(
        _password.text,
        _needsCode ? _code.text.trim() : null,
      );
      if (mounted) Navigator.of(context).pop(result);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = securityErrorMessage(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = t.settings.security_screen;
    final sb = context.sb;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: AutofillGroup(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.hint, style: sb.text.body.copyWith(color: sb.colors.inkMuted)),
            const SizedBox(height: 16),
            SbTextField(
              qaKey: widget.passwordKey,
              controller: _password,
              label: s.password,
              obscure: true,
              showLabel: t.ui.field.show_password,
              hideLabel: t.ui.field.hide_password,
              textInputAction: _needsCode ? TextInputAction.next : TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onChanged: (_) => setState(() {}),
              onSubmitted: _needsCode ? null : (_) => _submit(),
            ),
            if (_needsCode) ...[
              const SizedBox(height: 12),
              SbTextField(
                qaKey: widget.codeKey,
                controller: _code,
                label: s.code_or_recovery,
                mono: true,
                keyboardType: TextInputType.visiblePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _submit(),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(message: _error!, qaKey: widget.errorKey),
            ],
            const SizedBox(height: 20),
            SbButton(
              qaKey: widget.submitKey,
              label: widget.submitLabel,
              kind: widget.dangerous ? SbButtonKind.danger : SbButtonKind.filled,
              expanded: true,
              loading: _busy,
              onPressed: _ready ? _submit : null,
            ),
          ],
        ),
      ),
    );
  }
}
