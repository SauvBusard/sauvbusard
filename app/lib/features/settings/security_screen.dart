import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../auth/recovery_codes_view.dart';
import 'credential_sheet.dart';
import 'qr_view.dart';
import 'security_banner.dart';
import 'settings_errors.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

const _clipboardLifetime = Duration(seconds: 60);

String groupSecret(String secret) {
  final clean = secret.replaceAll(RegExp(r'\s'), '');
  final groups = <String>[
    for (var i = 0; i < clean.length; i += 4)
      clean.substring(i, i + 4 > clean.length ? clean.length : i + 4),
  ];
  return groups.join(' ');
}

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _enrolling = false;
  bool _busy = false;
  String? _error;
  TotpSetup? _setup;
  List<String>? _codes;
  Timer? _clipTimer;
  String? _copied;

  @override
  void dispose() {
    _clipTimer?.cancel();
    if (_copied != null) {
      unawaited(Clipboard.setData(const ClipboardData(text: '')));
    }
    _setup = null;
    _codes = null;
    _password.clear();
    _code.clear();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  void _resetEnrolment() {
    _password.clear();
    _code.clear();
    _setup = null;
    _error = null;
    _busy = false;
  }

  Future<void> _startSetup() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final setup = await ref
          .read(apiClientProvider)
          .setupTotp(password: _password.text);
      if (!mounted) return;
      setState(() {
        _setup = setup;
        _password.clear();
        _busy = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = securityErrorMessage(e);
      });
    }
  }

  Future<void> _enable() async {
    final code = _code.text.trim();
    if (_busy || code.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final codes = await ref.read(apiClientProvider).enableTotp(code);
      await ref.read(sessionProvider.notifier).refreshMe();
      unawaited(ref.read(securityBannerProvider.notifier).acknowledge());
      if (!mounted) return;
      setState(() {
        _resetEnrolment();
        _enrolling = false;
        _codes = codes;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = securityErrorMessage(e);
      });
    }
  }

  void _cancelEnrolment() {
    _stopClipboard();
    setState(() {
      _resetEnrolment();
      _enrolling = false;
    });
  }

  Future<void> _copySecret(String secret) async {
    await Clipboard.setData(ClipboardData(text: secret));
    _copied = secret;
    _clipTimer?.cancel();
    _clipTimer = Timer(_clipboardLifetime, _clearClipboard);
    if (mounted) SbToast.show(context, message: t.settings.security_screen.copied);
  }

  Future<void> _clearClipboard() async {
    final mine = _copied;
    _copied = null;
    if (mine == null) return;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (data?.text == mine) {
      await Clipboard.setData(const ClipboardData(text: ''));
    }
  }

  void _stopClipboard() {
    _clipTimer?.cancel();
    if (_copied != null) unawaited(_clearClipboard());
  }

  Future<void> _openApp(TotpSetup setup) async {
    final opened = await ref
        .read(externalNavigatorProvider)
        .open(Uri.parse(setup.otpauthUri))
        .then((v) => v, onError: (_) => false);
    if (!opened && mounted) {
      SbToast.show(context, message: t.settings.security_screen.open_app_failed);
    }
  }

  Future<void> _regenerate(Me user) async {
    final s = t.settings.security_screen;
    final api = ref.read(apiClientProvider);
    final codes = await showSbSheet<List<String>>(
      context: context,
      title: s.recovery_sheet_title,
      builder: (_) => CredentialSheet<List<String>>(
        hint: s.recovery_sheet_hint,
        submitLabel: s.recovery_submit,
        passwordKey: SettingsKeys.recoveryPassword,
        codeKey: user.totpEnabled ? SettingsKeys.recoveryCode : null,
        submitKey: SettingsKeys.recoverySubmit,
        errorKey: SettingsKeys.recoveryError,
        onSubmit: (password, code) =>
            api.regenerateRecoveryCodes(password: password, code: code),
      ),
    );
    if (codes == null || !mounted) return;
    await ref.read(sessionProvider.notifier).refreshMe();
    unawaited(ref.read(securityBannerProvider.notifier).acknowledge());
    if (!mounted) return;
    setState(() => _codes = codes);
  }

  Future<void> _disable() async {
    final s = t.settings.security_screen;
    final api = ref.read(apiClientProvider);
    final done = await showSbSheet<bool>(
      context: context,
      title: s.disable_title,
      builder: (_) => CredentialSheet<bool>(
        hint: s.disable_message,
        submitLabel: s.disable_confirm,
        dangerous: true,
        passwordKey: SettingsKeys.mfaDisablePassword,
        codeKey: SettingsKeys.mfaDisableCode,
        submitKey: SettingsKeys.mfaDisableConfirm,
        errorKey: SettingsKeys.mfaDisableError,
        onSubmit: (password, code) async {
          await api.disableTotp(password: password, code: code ?? '');
          return true;
        },
      ),
    );
    if (done != true || !mounted) return;
    await ref.read(sessionProvider.notifier).refreshMe();
    unawaited(ref.read(securityBannerProvider.notifier).acknowledge());
    if (mounted) SbToast.show(context, message: s.disabled_toast);
  }

  void _finishCodes() {
    setState(() => _codes = null);
    ref.read(sessionProvider.notifier).refreshMe();
  }

  @override
  Widget build(BuildContext context) {
    final s = t.settings.security_screen;
    final user = ref.watch(currentUserProvider);
    final online = ref.watch(onlineProvider).value ?? true;
    if (_codes != null) {
      return QaId(
        SettingsKeys.securityScreen,
        child: SettingsPage(
          title: s.recovery_screen_title,
          scrollable: false,
          onBack: _finishCodes,
          child: RecoveryCodesView(
            codes: _codes!,
            doneLabel: s.recovery_done,
            onDone: _finishCodes,
          ),
        ),
      );
    }
    return QaId(
      SettingsKeys.securityScreen,
      child: SettingsPage(
        title: s.title,
        child: user == null
            ? const SizedBox.shrink()
            : !online && !_enrolling
            ? SizedBox(
                height: 360,
                child: SbEmptyState(
                  qaKey: SettingsKeys.securityOffline,
                  illustration: SbIllustrationKind.offline,
                  title: s.offline,
                  message: s.offline_hint,
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  MfaStatusCard(
                    enabled: user.totpEnabled,
                    enrolling: _enrolling,
                    onEnable: () => setState(() => _enrolling = true),
                    onCancel: _cancelEnrolment,
                    onDisable: _disable,
                  ),
                  if (user.isAdmin && !user.totpEnabled) ...[
                    const SizedBox(height: 12),
                    SbCard(
                      tone: SbTone.warning,
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.admin_panel_settings_outlined,
                            size: 20,
                            color: sbToneColors(context.sb, SbTone.warning).accent,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              s.admin_notice,
                              style: context.sb.text.bodySmall.copyWith(
                                color: sbToneColors(context.sb, SbTone.warning).fg,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_enrolling) ...[
                    const SizedBox(height: 16),
                    MfaEnrolmentSteps(
                      setup: _setup,
                      password: _password,
                      code: _code,
                      busy: _busy,
                      error: _error,
                      onPasswordChanged: () => setState(() {}),
                      onCodeChanged: () {
                        setState(() {});
                        if (_code.text.length == 6) _enable();
                      },
                      onSubmitPassword: _startSetup,
                      onSubmitCode: _enable,
                      onCopy: _copySecret,
                      onOpenApp: _openApp,
                    ),
                  ],
                  const SizedBox(height: 24),
                  RecoveryCodesCard(
                    remaining: user.recoveryCodesRemaining,
                    onRegenerate: () => _regenerate(user),
                  ),
                  const SizedBox(height: 24),
                  SettingsGroup(
                    children: [
                      SbListRow(
                        qaKey: SettingsKeys.events,
                        leading: const Icon(Icons.history_rounded),
                        title: s.journal,
                        subtitle: s.journal_hint,
                        chevron: true,
                        onTap: () => context.push('/settings/security/journal'),
                      ),
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

class MfaStatusCard extends StatelessWidget {
  const MfaStatusCard({
    super.key,
    required this.enabled,
    required this.enrolling,
    required this.onEnable,
    required this.onCancel,
    required this.onDisable,
  });

  final bool enabled;
  final bool enrolling;
  final VoidCallback onEnable;
  final VoidCallback onCancel;
  final VoidCallback onDisable;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final s = t.settings.security_screen;
    return SbCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                enabled ? Icons.verified_user_rounded : Icons.shield_outlined,
                size: 28,
                color: enabled ? sb.colors.primary : sb.colors.inkMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    QaId(
                      SettingsKeys.mfaStatus,
                      child: Text(
                        enabled ? s.mfa_on : s.mfa_off,
                        style: sb.text.titleSmall.copyWith(
                          color: enabled ? sb.colors.primary : sb.colors.inkMuted,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      enabled ? s.mfa_on_hint : s.mfa_off_hint,
                      style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (enabled)
            SbButton(
              qaKey: SettingsKeys.mfaDisable,
              label: s.disable,
              kind: SbButtonKind.dangerOutline,
              expanded: true,
              onPressed: onDisable,
            )
          else if (enrolling)
            SbButton(
              qaKey: SettingsKeys.mfaCancel,
              label: s.cancel,
              kind: SbButtonKind.outline,
              expanded: true,
              onPressed: onCancel,
            )
          else
            SbButton(
              qaKey: SettingsKeys.mfaEnable,
              label: s.enable,
              expanded: true,
              onPressed: onEnable,
            ),
        ],
      ),
    );
  }
}

class RecoveryCodesCard extends StatelessWidget {
  const RecoveryCodesCard({super.key, required this.remaining, required this.onRegenerate});

  final int remaining;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final s = t.settings.security_screen;
    final text = remaining == 0
        ? s.recovery_remaining_none
        : remaining == 1
        ? s.recovery_remaining_one
        : s.recovery_remaining_many(count: remaining);
    return SbCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s.recovery_title, style: sb.text.titleSmall),
          const SizedBox(height: 4),
          QaId(
            SettingsKeys.recoveryRemaining,
            child: Text(
              text,
              style: sb.text.label.copyWith(
                color: remaining <= 2 ? sb.colors.danger : sb.colors.ink,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            s.recovery_hint,
            style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
          ),
          const SizedBox(height: 16),
          SbButton(
            qaKey: SettingsKeys.recoveryRegenerate,
            label: s.recovery_regenerate,
            kind: SbButtonKind.outline,
            expanded: true,
            onPressed: onRegenerate,
          ),
        ],
      ),
    );
  }
}

class MfaEnrolmentSteps extends StatelessWidget {
  const MfaEnrolmentSteps({
    super.key,
    required this.setup,
    required this.password,
    required this.code,
    required this.busy,
    required this.error,
    required this.onPasswordChanged,
    required this.onCodeChanged,
    required this.onSubmitPassword,
    required this.onSubmitCode,
    required this.onCopy,
    required this.onOpenApp,
  });

  final TotpSetup? setup;
  final TextEditingController password;
  final TextEditingController code;
  final bool busy;
  final String? error;
  final VoidCallback onPasswordChanged;
  final VoidCallback onCodeChanged;
  final VoidCallback onSubmitPassword;
  final VoidCallback onSubmitCode;
  final ValueChanged<String> onCopy;
  final ValueChanged<TotpSetup> onOpenApp;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final s = t.settings.security_screen;
    final setup = this.setup;
    final step1Done = setup != null;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _StepCard(
            number: 1,
            title: step1Done ? s.step1_done : s.step1_title,
            state: step1Done ? _StepState.done : _StepState.active,
            child: step1Done
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SbTextField(
                        qaKey: SettingsKeys.mfaPassword,
                        controller: password,
                        label: s.password,
                        obscure: true,
                        showLabel: t.ui.field.show_password,
                        hideLabel: t.ui.field.hide_password,
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onChanged: (_) => onPasswordChanged(),
                        onSubmitted: (_) => onSubmitPassword(),
                      ),
                      const SizedBox(height: 12),
                      SbButton(
                        qaKey: SettingsKeys.mfaPasswordSubmit,
                        label: s.password_next,
                        expanded: true,
                        loading: busy,
                        onPressed: password.text.isEmpty ? null : onSubmitPassword,
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          _StepCard(
            number: 2,
            title: s.step2_title,
            state: setup == null ? _StepState.locked : _StepState.active,
            child: setup == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.step2_hint,
                        style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: QaId(
                          SettingsKeys.mfaQr,
                          child: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFFFF),
                              borderRadius: BorderRadius.circular(SbRadius.s),
                              border: Border.all(
                                color: sb.isSun ? sb.colors.lineStrong : sb.colors.line,
                                width: sb.borderWidth,
                              ),
                            ),
                            child: QrView(
                              data: setup.otpauthUri,
                              semanticLabel: s.qr_label,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(s.secret_label, style: sb.text.labelSmall),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Expanded(
                            child: QaId(
                              SettingsKeys.mfaSecret,
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: sb.colors.surfaceSunken,
                                  borderRadius: BorderRadius.circular(SbRadius.s),
                                ),
                                child: Text(groupSecret(setup.secret), style: sb.text.mono),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          QaId(
                            SettingsKeys.mfaCopy,
                            child: SbPressable(
                              onTap: () => onCopy(setup.secret),
                              radius: 24,
                              semanticLabel: s.copy,
                              excludeChildSemantics: true,
                              child: SizedBox(
                                width: sb.target,
                                height: sb.target,
                                child: Icon(Icons.content_copy_rounded, color: sb.colors.ink),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SbButton(
                        qaKey: SettingsKeys.mfaOpenApp,
                        label: s.open_app,
                        kind: SbButtonKind.outline,
                        expanded: true,
                        leading: const Icon(Icons.open_in_new_rounded),
                        onPressed: () => onOpenApp(setup),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          _StepCard(
            number: 3,
            title: s.step3_title,
            state: setup == null ? _StepState.locked : _StepState.active,
            child: setup == null
                ? null
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        s.step3_hint,
                        style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                      ),
                      const SizedBox(height: 12),
                      SbTextField(
                        qaKey: SettingsKeys.mfaCode,
                        controller: code,
                        label: s.code,
                        mono: true,
                        maxLength: 6,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        onChanged: (_) => onCodeChanged(),
                        onSubmitted: (_) => onSubmitCode(),
                      ),
                      const SizedBox(height: 12),
                      SbButton(
                        qaKey: SettingsKeys.mfaConfirm,
                        label: s.confirm,
                        expanded: true,
                        loading: busy,
                        onPressed: code.text.trim().length < 6 ? null : onSubmitCode,
                      ),
                    ],
                  ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            InlineError(message: error!, qaKey: SettingsKeys.mfaError),
          ],
        ],
      ),
    );
  }
}

enum _StepState { locked, active, done }

class _StepCard extends StatelessWidget {
  const _StepCard({
    required this.number,
    required this.title,
    required this.state,
    this.child,
  });

  final int number;
  final String title;
  final _StepState state;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final locked = state == _StepState.locked;
    final done = state == _StepState.done;
    final badge = Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: done ? c.primary : (locked ? c.surfaceSunken : c.primaryContainer),
        border: Border.all(
          color: locked ? c.line : c.primary,
          width: sb.isSun ? 2 : 1,
        ),
      ),
      alignment: Alignment.center,
      child: done
          ? Icon(Icons.check_rounded, size: 20, color: c.onPrimary)
          : Text(
              '$number',
              style: sb.text.label.copyWith(
                color: locked ? c.inkMuted : c.onPrimaryContainer,
              ),
            ),
    );
    return Semantics(
      container: true,
      label: t.settings.security_screen.step(n: number),
      child: SbCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                badge,
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: sb.text.titleSmall.copyWith(
                      color: locked ? c.inkMuted : c.ink,
                    ),
                  ),
                ),
              ],
            ),
            if (child != null) ...[const SizedBox(height: 16), child!],
          ],
        ),
      ),
    );
  }
}
