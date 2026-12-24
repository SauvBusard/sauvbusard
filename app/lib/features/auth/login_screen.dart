import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/diagnostic_actions.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _login = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _login.dispose();
    _password.dispose();
    super.dispose();
  }

  String? get _loginError =>
      _submitted && _login.text.trim().isEmpty
      ? t.auth.login.login_required
      : null;

  String? get _passwordError =>
      _submitted && _password.text.isEmpty
      ? t.auth.login.password_required
      : null;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (_login.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() => _busy = true);
    try {
      final outcome = await ref
          .read(sessionProvider.notifier)
          .login(login: _login.text.trim(), password: _password.text);
      TextInput.finishAutofillContext();
      if (outcome is MfaRequired && mounted) {
        _password.clear();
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
    final sb = context.sb;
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
        AuthKeys.accountDeletionScheduled,
        t.auth.account_deletion_scheduled,
      ),
      null => null,
    };
    return QaId(
      AuthKeys.loginScreen,
      child: AuthLayout(
        hero: true,
        partner: true,
        children: [
          if (noticeText != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(SbRadius.s),
              child: SbNotice(
                message: noticeText.$2,
                icon: Icons.info_outline_rounded,
                qaKey: noticeText.$1,
                onDismiss: () =>
                    ref.read(authNoticeProvider.notifier).set(null),
                dismissLabel: t.common.close,
                dismissQaKey: AuthKeys.noticeDismiss,
              ),
            ),
            const SizedBox(height: 16),
          ],
          AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SbTextField(
                  controller: _login,
                  label: t.auth.login.pseudonym,
                  qaKey: AuthKeys.loginEmail,
                  errorText: _loginError,
                  keyboardType: TextInputType.text,
                  autofillHints: const [AutofillHints.username],
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 12),
                SbTextField(
                  controller: _password,
                  label: t.auth.login.password,
                  qaKey: AuthKeys.loginPassword,
                  obscure: true,
                  showLabel: t.auth.login.show_password,
                  hideLabel: t.auth.login.hide_password,
                  errorText: _passwordError,
                  autofillHints: const [AutofillHints.password],
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            AuthErrorBox(message: _error!),
          ],
          const SizedBox(height: 16),
          SbButton(
            label: t.auth.login.submit,
            expanded: true,
            loading: _busy,
            onPressed: _submit,
            qaKey: AuthKeys.loginSubmit,
          ),
          const SizedBox(height: 4),
          Center(
            child: SbButton(
              label: t.auth.login.forgot,
              kind: SbButtonKind.text,
              onPressed: () => context.push('/recover'),
              qaKey: AuthKeys.loginForgot,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: Divider(color: sb.colors.line, height: 1)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  t.auth.login.or,
                  style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
                ),
              ),
              Expanded(child: Divider(color: sb.colors.line, height: 1)),
            ],
          ),
          const SizedBox(height: 16),
          SbButton(
            label: t.auth.login.to_register,
            kind: SbButtonKind.outline,
            expanded: true,
            onPressed: () => context.push('/register'),
            qaKey: AuthKeys.loginToRegister,
          ),
          const SizedBox(height: 4),
          Center(
            child: SbButton(
              label: t.settings.diagnostic_link,
              kind: SbButtonKind.text,
              onPressed: () => showDiagnosticSheet(context, ref),
              qaKey: AuthKeys.loginDiagnostic,
            ),
          ),
        ],
      ),
    );
  }
}
