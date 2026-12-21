import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _pseudonymPattern = RegExp(r'^[A-Za-z0-9_.-]{3,32}$');

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _email = TextEditingController();
  final _pseudonym = TextEditingController();
  final _password = TextEditingController();
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _pseudonym.dispose();
    _password.dispose();
    super.dispose();
  }

  String? get _emailError {
    final value = _email.text.trim();
    if (value.isEmpty || _emailPattern.hasMatch(value)) return null;
    return t.auth.register.email_invalid;
  }

  String? get _pseudonymError {
    final value = _pseudonym.text;
    if (value.isEmpty || _pseudonymPattern.hasMatch(value)) return null;
    return t.auth.register.pseudonym_invalid;
  }

  String? get _passwordError {
    final value = _password.text;
    if (value.isEmpty) return null;
    if (value.length < 10) return t.auth.register.password_min;
    if (value.length > 128) return t.auth.register.password_max;
    return null;
  }

  bool get _valid =>
      _emailPattern.hasMatch(_email.text.trim()) &&
      _pseudonymPattern.hasMatch(_pseudonym.text) &&
      _password.text.length >= 10 &&
      _password.text.length <= 128;

  bool get _canSubmit => _valid && _consent && !_busy;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .register(
            email: _email.text.trim(),
            pseudonym: _pseudonym.text,
            password: _password.text,
          );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return QaId(
      AuthKeys.registerScreen,
      child: AuthLayout(
        title: t.auth.register.title,
        showBack: true,
        children: [
          QaId(
            AuthKeys.registerEmail,
            child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: t.auth.register.email,
                errorText: _emailError,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),
          QaId(
            AuthKeys.registerPseudonym,
            child: TextField(
              controller: _pseudonym,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(
                labelText: t.auth.register.pseudonym,
                helperText: t.auth.register.pseudonym_hint,
                errorText: _pseudonymError,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),
          QaId(
            AuthKeys.registerPassword,
            child: TextField(
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.newPassword],
              decoration: InputDecoration(
                labelText: t.auth.register.password,
                errorText: _passwordError,
              ),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: 8),
          QaId(
            AuthKeys.registerPolicyLink,
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => context.push('/privacy'),
                child: Text(t.auth.register.policy_link),
              ),
            ),
          ),
          QaId(
            AuthKeys.registerConsent,
            child: CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _consent,
              title: Text(t.auth.register.consent),
              onChanged: (v) => setState(() => _consent = v ?? false),
            ),
          ),
          if (_error != null)
            QaId(
              AuthKeys.error,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          const SizedBox(height: 8),
          QaId(
            AuthKeys.registerSubmit,
            child: FilledButton(
              onPressed: _canSubmit ? _submit : null,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(t.auth.register.submit),
            ),
          ),
          const SizedBox(height: 8),
          QaId(
            AuthKeys.registerToLogin,
            child: TextButton(
              onPressed: () => context.pop(),
              child: Text(t.auth.register.to_login),
            ),
          ),
        ],
      ),
    );
  }
}
