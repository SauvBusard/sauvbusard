import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';
import 'credential_rules.dart';
import 'identity_fields.dart';
import 'membership_card_upload.dart';
import 'register_card_group.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _pseudonym = TextEditingController();
  final _displayName = TextEditingController();
  final _password = TextEditingController();
  final _note = TextEditingController();
  final _identity = IdentityControllers();
  final _pseudonymFocus = FocusNode();
  final _passwordFocus = FocusNode();
  bool _policy = false;
  bool _rules = false;
  bool _busy = false;
  bool _submitted = false;
  bool _pseudonymTouched = false;
  bool _passwordTouched = false;
  Uint8List? _card;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pseudonymFocus.addListener(() {
      if (!_pseudonymFocus.hasFocus && !_pseudonymTouched) {
        setState(() => _pseudonymTouched = true);
      }
    });
    _passwordFocus.addListener(() {
      if (!_passwordFocus.hasFocus && !_passwordTouched) {
        setState(() => _passwordTouched = true);
      }
    });
  }

  @override
  void dispose() {
    _pseudonymFocus.dispose();
    _passwordFocus.dispose();
    _pseudonym.dispose();
    _displayName.dispose();
    _password.dispose();
    _note.dispose();
    _identity.dispose();
    super.dispose();
  }

  String? get _pseudonymError {
    final value = _pseudonym.text;
    if (value.isEmpty) {
      return _submitted ? t.auth.register.pseudonym_required : null;
    }
    return pseudonymProblem(value, complete: _pseudonymTouched || _submitted);
  }

  bool get _passwordShowError => _passwordTouched || _submitted;

  String? get _passwordError => _password.text.isEmpty && _submitted
      ? t.auth.register.password_required
      : null;

  bool get _valid =>
      _identity.valid &&
      pseudonymPattern.hasMatch(_pseudonym.text) &&
      _password.text.length >= passwordMin &&
      _password.text.length <= passwordMax;

  Future<void> _register() => ref
      .read(sessionProvider.notifier)
      .register(
        pseudonym: _pseudonym.text,
        password: _password.text,
        firstName: _identity.firstName.text.trim(),
        lastName: _identity.lastName.text.trim(),
        email: _identity.email.text.trim(),
        displayName: _displayName.text.trim(),
        note: _note.text.trim(),
      );

  Future<void> _submit() async {
    if (_busy || !_policy || !_rules) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_valid) return;
    setState(() => _busy = true);
    final uploader = ref.read(cardUploadProvider.notifier);
    try {
      final policy = (await ref.read(referenceProvider.future)).membershipCard;
      final card = policy.required ? _card : null;
      if (policy.required && card == null) return;
      try {
        await _register();
      } on ApiException catch (e) {
        if (e.code != 'consent_version_mismatch') rethrow;
        ref.invalidate(referenceProvider);
        await _register();
      }
      TextInput.finishAutofillContext();
      if (card != null) unawaited(uploader.send(card));
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final reference = ref.watch(referenceProvider);
    final closed = reference.value?.registrationOpen == false;
    final cardRequired = reference.value?.membershipCard.required ?? false;
    final cardMissing = cardRequired && _card == null;
    final bothChecked = _policy && _rules;
    final ready = bothChecked && !cardMissing;
    final gap = const SizedBox(height: 12);
    return QaId(
      AuthKeys.registerScreen,
      child: AutofillGroup(
        child: AuthLayout(
          title: t.auth.register.title,
          showBack: true,
          reason: ready
              ? null
              : cardMissing
              ? t.auth.register.submit_reason_card
              : t.auth.register.submit_reason,
          primary: SbButton(
            label: t.auth.register.submit,
            expanded: true,
            loading: _busy,
            onPressed: ready && !closed ? _submit : null,
            qaKey: AuthKeys.registerSubmit,
          ),
          children: [
            if (closed) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(SbRadius.s),
                child: SbNotice(
                  message: t.auth.register.closed,
                  kind: SbNoticeKind.warning,
                ),
              ),
              const SizedBox(height: 16),
            ],
            _group(sb, t.auth.register.group_identity),
            IdentityFields(
              controllers: _identity,
              submitted: _submitted,
              firstNameKey: AuthKeys.registerFirstName,
              lastNameKey: AuthKeys.registerLastName,
              emailKey: AuthKeys.registerEmail,
              onChanged: () => setState(() {}),
            ),
            gap,
            SbTextField(
              controller: _pseudonym,
              label: t.auth.register.pseudonym,
              hint: t.auth.register.pseudonym_placeholder,
              helper: t.auth.register.pseudonym_hint,
              errorText: _pseudonymError,
              focusNode: _pseudonymFocus,
              qaKey: AuthKeys.registerPseudonym,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newUsername],
              onChanged: (_) => setState(() {}),
            ),
            gap,
            SbTextField(
              controller: _displayName,
              label: t.auth.register.display_name,
              qaKey: AuthKeys.registerDisplayName,
              maxLength: 64,
              textInputAction: TextInputAction.next,
            ),
            gap,
            SbTextField(
              controller: _password,
              label: t.auth.register.password,
              qaKey: AuthKeys.registerPassword,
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
              showError: _passwordShowError,
              qaKey: AuthKeys.registerPasswordGauge,
            ),
            const SizedBox(height: 24),
            _group(sb, t.auth.register.group_admin),
            SbTextField(
              controller: _note,
              label: t.auth.register.note,
              hint: t.auth.register.note_placeholder,
              qaKey: AuthKeys.registerNote,
              minLines: 3,
              maxLines: 5,
              maxLength: 280,
              counter: true,
            ),
            const SizedBox(height: 24),
            if (cardRequired) ...[
              _group(sb, t.auth.register.group_card),
              RegisterCardGroup(
                enabled: !_busy,
                onChanged: (jpeg) => setState(() => _card = jpeg),
              ),
              const SizedBox(height: 24),
            ],
            _group(sb, t.auth.register.group_commitments),
            AuthCheckRow(
              value: _policy,
              onChanged: (v) => setState(() => _policy = v),
              label: t.auth.register.consent,
              qaKey: AuthKeys.registerConsent,
              link: AuthLink(
                label: t.auth.register.policy_link,
                qaKey: AuthKeys.registerPolicyLink,
                onTap: () => context.push('/privacy'),
              ),
            ),
            const SizedBox(height: 4),
            AuthCheckRow(
              value: _rules,
              onChanged: (v) => setState(() => _rules = v),
              label: t.auth.register.rules,
              qaKey: AuthKeys.registerRules,
              link: AuthLink(
                label: t.auth.register.rules_link,
                qaKey: AuthKeys.registerRulesLink,
                onTap: () => context.push('/rules'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              AuthErrorBox(message: _error!),
            ],
            const SizedBox(height: 8),
            Center(
              child: SbButton(
                label: t.auth.register.to_login,
                kind: SbButtonKind.text,
                onPressed: () => context.pop(),
                qaKey: AuthKeys.registerToLogin,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _group(SbTheme sb, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      header: true,
      child: Text(label, style: sb.text.titleSmall),
    ),
  );
}
