import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';

class MfaScreen extends ConsumerStatefulWidget {
  const MfaScreen({super.key, required this.mfaToken});

  final String? mfaToken;

  @override
  ConsumerState<MfaScreen> createState() => _MfaScreenState();
}

class _MfaScreenState extends ConsumerState<MfaScreen> {
  final _code = TextEditingController();
  bool _recovery = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.mfaToken == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/login');
      });
    }
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _recovery = !_recovery;
      _error = null;
      _code.clear();
    });
  }

  void _onChanged(String value) {
    if (_recovery) {
      final formatted = formatRecoveryCode(value);
      if (formatted != value) {
        _code.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
      }
    } else if (value.length == 6 && !_busy) {
      _submit();
    }
    setState(() {});
  }

  Future<void> _submit() async {
    final token = widget.mfaToken;
    if (token == null || _busy) return;
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = t.auth.mfa.code_required);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .loginMfa(mfaToken: token, code: code);
    } catch (e) {
      if (!mounted || ref.read(sessionProvider) is SessionBlocked) return;
      if (isMfaTokenExpired(e)) {
        SbToast.show(context, message: t.auth.mfa.expired);
        context.go('/login');
        return;
      }
      setState(() {
        _error = authErrorMessage(e);
        _code.clear();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return QaId(
      AuthKeys.mfaScreen,
      child: AutofillGroup(
        child: AuthLayout(
          showBack: true,
          headline: t.auth.mfa.title,
          intro: _recovery ? t.auth.mfa.body_recovery : t.auth.mfa.body,
          primary: SbButton(
            label: t.auth.mfa.submit,
            expanded: true,
            loading: _busy,
            onPressed: _submit,
            qaKey: AuthKeys.mfaSubmit,
          ),
          children: [
            AuthCodeField(
              key: ValueKey(_recovery),
              controller: _code,
              label: _recovery ? t.auth.mfa.code_recovery : t.auth.mfa.code,
              qaKey: AuthKeys.mfaCode,
              autofocus: true,
              keyboardType: _recovery
                  ? TextInputType.text
                  : TextInputType.number,
              formatters: _recovery
                  ? null
                  : [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
              fontSize: _recovery ? 20 : 28,
              letterSpacing: _recovery ? 1 : 8,
              autofillHints: _recovery
                  ? null
                  : const [AutofillHints.oneTimeCode],
              onChanged: _onChanged,
              onSubmitted: (_) => _submit(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              AuthErrorBox(message: _error!),
            ],
            const SizedBox(height: 16),
            Center(
              child: SbButton(
                label: _recovery ? t.auth.mfa.use_app : t.auth.mfa.use_recovery,
                kind: SbButtonKind.text,
                onPressed: _toggle,
                qaKey: AuthKeys.mfaUseRecovery,
              ),
            ),
            SizedBox(height: sb.margin),
          ],
        ),
      ),
    );
  }
}
