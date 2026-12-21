import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_busy && _email.text.trim().isNotEmpty && _password.text.isNotEmpty;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .login(login: _email.text.trim(), password: _password.text);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = ref.watch(authNoticeProvider);
    final noticeText = switch (notice) {
      AuthNotice.sessionExpired => (
        AuthKeys.sessionExpired,
        t.auth.session_expired,
      ),
      AuthNotice.accountDeleted => (
        AuthKeys.accountDeleted,
        t.auth.account_deleted,
      ),
      AuthNotice.accountDeletionScheduled => (
        'auth.account_deletion_scheduled',
        t.auth.account_deletion_scheduled,
      ),
      null => null,
    };
    return QaId(
      AuthKeys.loginScreen,
      child: AuthLayout(
        title: t.auth.login.title,
        children: [
          if (noticeText != null) ...[
            QaId(
              noticeText.$1,
              child: MaterialBanner(
                content: Text(noticeText.$2),
                actions: [
                  TextButton(
                    onPressed: () =>
                        ref.read(authNoticeProvider.notifier).set(null),
                    child: Text(t.common.close),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          QaId(
            AuthKeys.loginEmail,
            child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: t.auth.login.email),
              onChanged: (_) => setState(() {}),
            ),
          ),
          const SizedBox(height: 12),
          QaId(
            AuthKeys.loginPassword,
            child: TextField(
              controller: _password,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(labelText: t.auth.login.password),
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            QaId(
              AuthKeys.error,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          QaId(
            AuthKeys.loginSubmit,
            child: FilledButton(
              onPressed: _canSubmit ? _submit : null,
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(t.auth.login.submit),
            ),
          ),
          const SizedBox(height: 8),
          QaId(
            AuthKeys.loginToRegister,
            child: TextButton(
              onPressed: () => context.push('/register'),
              child: Text(t.auth.login.to_register),
            ),
          ),
        ],
      ),
    );
  }
}
