import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';
import 'credential_rules.dart';

class RecoverScreen extends ConsumerStatefulWidget {
  const RecoverScreen({super.key});

  @override
  ConsumerState<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends ConsumerState<RecoverScreen> {
  final _login = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  final _passwordFocus = FocusNode();
  bool _submitted = false;
  bool _passwordTouched = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _passwordFocus.addListener(() {
      if (!_passwordFocus.hasFocus && !_passwordTouched) {
        setState(() => _passwordTouched = true);
      }
    });
  }

  @override
  void dispose() {
    _passwordFocus.dispose();
    _login.dispose();
    _code.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  String? get _loginError => _submitted && _login.text.trim().isEmpty
      ? t.auth.recover.login_required
      : null;

  String? get _codeError => _submitted && _code.text.trim().isEmpty
      ? t.auth.recover.code_required
      : null;

  String? get _passwordError => _password.text.isEmpty && _submitted
      ? t.auth.recover.password_required
      : null;

  String? get _confirmError =>
      _confirm.text.isNotEmpty && _confirm.text != _password.text
      ? t.auth.recover.mismatch
      : null;

  bool get _valid =>
      _login.text.trim().isNotEmpty &&
      _code.text.trim().isNotEmpty &&
      _password.text.length >= passwordMin &&
      _password.text.length <= passwordMax &&
      _confirm.text == _password.text;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_valid) return;
    setState(() => _busy = true);
    try {
      final outcome = await ref
          .read(sessionProvider.notifier)
          .recover(
            login: _login.text.trim(),
            code: normalizeRecoverCode(_code.text),
            newPassword: _password.text,
          );
      TextInput.finishAutofillContext();
      if (outcome is MfaRequired && mounted) {
        _password.clear();
        _confirm.clear();
        await context.push('/login/mfa', extra: outcome.token);
      }
    } catch (e) {
      if (!mounted || ref.read(sessionProvider) is SessionBlocked) return;
      setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return QaId(
      AuthKeys.recoverScreen,
      child: AutofillGroup(
        child: AuthLayout(
          showBack: true,
          headline: t.auth.recover.title,
          intro: t.auth.recover.body,
          primary: SbButton(
            label: t.auth.recover.submit,
            expanded: true,
            loading: _busy,
            onPressed: _submit,
            qaKey: AuthKeys.recoverSubmit,
          ),
          children: [
            SbTextField(
              controller: _login,
              label: t.auth.recover.login,
              qaKey: AuthKeys.recoverLogin,
              errorText: _loginError,
              autofillHints: const [AutofillHints.username],
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
            ),
            gap,
            SbTextField(
              controller: _code,
              label: t.auth.recover.code,
              helper: t.auth.recover.code_hint,
              qaKey: AuthKeys.recoverCode,
              errorText: _codeError,
              mono: true,
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
            ),
            gap,
            SbTextField(
              controller: _password,
              label: t.auth.recover.password,
              qaKey: AuthKeys.recoverPassword,
              obscure: true,
              showLabel: t.auth.login.show_password,
              hideLabel: t.auth.login.hide_password,
              errorText: _passwordError,
              focusNode: _passwordFocus,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            PasswordGauge(
              length: _password.text.length,
              showError: _passwordTouched || _submitted,
              qaKey: AuthKeys.recoverPasswordGauge,
            ),
            gap,
            SbTextField(
              controller: _confirm,
              label: t.auth.recover.confirm,
              qaKey: AuthKeys.recoverConfirm,
              obscure: true,
              showLabel: t.auth.login.show_password,
              hideLabel: t.auth.login.hide_password,
              errorText: _confirmError,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              gap,
              AuthErrorBox(message: _error!, qaKey: AuthKeys.recoverError),
            ],
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(SbRadius.s),
              child: SbNotice(
                message: t.auth.recover.keeps_2fa,
                icon: Icons.shield_outlined,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
