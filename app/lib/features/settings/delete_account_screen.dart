import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

const _defaultGraceDays = 28;

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _deleteContent = false;
  bool _immediate = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _needsCode => ref.read(currentUserProvider)?.totpEnabled ?? false;

  bool get _ready =>
      _password.text.isNotEmpty && (!_needsCode || _code.text.trim().isNotEmpty);

  int get _graceDays =>
      ref.read(referenceProvider).value?.accountDeletionGraceDays ?? _defaultGraceDays;

  String _errorFor(ApiException e) {
    final d = t.settings.delete;
    if (e.isNetwork) return t.common.error_network;
    return switch (e.code) {
      'invalid_credentials' => d.wrong_password,
      'mfa_invalid' => d.wrong_code,
      'mfa_locked' => t.settings.security_screen.errors.mfa_locked,
      'rate_limited' => t.settings.security_screen.errors.rate_limited,
      'validation' => d.last_admin,
      _ => t.common.error_generic,
    };
  }

  Future<void> _confirm() async {
    if (_busy || !_ready) return;
    final d = t.settings.delete;
    final due = ref.read(clockProvider).now().add(Duration(days: _graceDays));
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => QaId(
        SettingsKeys.deleteConfirmDialog,
        child: SbConfirmDialog(
          title: d.dialog_title,
          message: [
            _immediate
                ? d.dialog_message_immediate
                : d.dialog_message_grace(date: SbFormat.longDate(due)),
            _deleteContent ? d.dialog_content_delete : d.dialog_content_anonymise,
          ].join(' '),
          confirmLabel: d.dialog_confirm,
          cancelLabel: t.common.cancel,
          destructive: true,
          confirmQaKey: SettingsKeys.deleteConfirmDialogOk,
          cancelQaKey: SettingsKeys.deleteConfirmDialogCancel,
        ),
      ),
    );
    if (ok != true || !mounted) return;
    await _submit();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final session = ref.read(sessionProvider.notifier);
    try {
      await ref
          .read(apiClientProvider)
          .requestDeletion(
            password: _password.text,
            code: _needsCode ? _code.text.trim() : null,
            deleteContent: _deleteContent,
            immediate: _immediate,
          );
      if (_immediate) {
        await session.accountDeleted();
      } else {
        await session.accountDeletionScheduled();
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _errorFor(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final d = t.settings.delete;
    final needsCode = ref.watch(currentUserProvider.select((u) => u?.totpEnabled ?? false));
    final days = ref.watch(referenceProvider).value?.accountDeletionGraceDays ?? _defaultGraceDays;
    return QaId(
      SettingsKeys.deleteScreen,
      child: SettingsPage(
        title: t.settings.delete_title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(d.intro, style: sb.text.body.copyWith(color: sb.colors.inkMuted)),
            const SizedBox(height: 20),
            Semantics(header: true, child: Text(d.choose, style: sb.text.titleSmall)),
            const SizedBox(height: 12),
            DeleteModeCard(
              qaKey: SettingsKeys.deleteModeAnonymise,
              selected: !_deleteContent,
              title: d.anonymise,
              keeps: d.anonymise_keeps,
              erases: d.anonymise_erases,
              onTap: () => setState(() => _deleteContent = false),
            ),
            const SizedBox(height: 12),
            DeleteModeCard(
              qaKey: SettingsKeys.deleteModeDelete,
              selected: _deleteContent,
              title: d.delete_all,
              keeps: d.delete_all_keeps,
              erases: d.delete_all_erases,
              onTap: () => setState(() => _deleteContent = true),
            ),
            const SizedBox(height: 16),
            _CheckRow(
              qaKey: SettingsKeys.deleteImmediate,
              value: _immediate,
              label: d.immediate,
              hint: d.immediate_hint(days: days),
              onChanged: (v) => setState(() => _immediate = v),
            ),
            const SizedBox(height: 20),
            SbTextField(
              qaKey: SettingsKeys.deletePassword,
              controller: _password,
              label: d.password,
              obscure: true,
              showLabel: t.ui.field.show_password,
              hideLabel: t.ui.field.hide_password,
              textInputAction: needsCode ? TextInputAction.next : TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onChanged: (_) => setState(() {}),
              onSubmitted: needsCode ? null : (_) => _confirm(),
            ),
            if (needsCode) ...[
              const SizedBox(height: 12),
              SbTextField(
                qaKey: SettingsKeys.deleteCode,
                controller: _code,
                label: d.code,
                mono: true,
                keyboardType: TextInputType.visiblePassword,
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.oneTimeCode],
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _confirm(),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(message: _error!, qaKey: SettingsKeys.deleteError),
            ],
            const SizedBox(height: 24),
            SbButton(
              qaKey: SettingsKeys.deleteConfirm,
              label: d.confirm,
              kind: SbButtonKind.danger,
              expanded: true,
              loading: _busy,
              onPressed: _ready ? _confirm : null,
            ),
          ],
        ),
      ),
    );
  }
}

class DeleteModeCard extends StatelessWidget {
  const DeleteModeCard({
    super.key,
    required this.qaKey,
    required this.selected,
    required this.title,
    required this.keeps,
    required this.erases,
    required this.onTap,
  });

  final String qaKey;
  final bool selected;
  final String title;
  final String keeps;
  final String erases;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final border = selected ? c.primary : (sb.isSun ? c.lineStrong : c.line);
    Widget bullet(IconData icon, Color color, String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: sb.text.bodySmall)),
        ],
      ),
    );
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: onTap,
        selected: selected,
        inGroup: true,
        haptic: true,
        radius: SbRadius.m,
        semanticLabel: title,
        excludeChildSemantics: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: selected ? c.primaryContainer : c.surface,
            borderRadius: BorderRadius.circular(SbRadius.m),
            border: Border.all(color: border, width: selected || sb.isSun ? 2 : 1),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? c.primary : c.inkMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: sb.text.label),
                    bullet(Icons.check_rounded, c.primary, keeps),
                    bullet(Icons.delete_outline_rounded, c.danger, erases),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.qaKey,
    required this.value,
    required this.label,
    required this.hint,
    required this.onChanged,
  });

  final String qaKey;
  final bool value;
  final String label;
  final String hint;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: () => onChanged(!value),
        toggled: value,
        radius: SbRadius.s,
        haptic: true,
        semanticLabel: '$label. $hint',
        excludeChildSemantics: true,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: sb.target),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: sb.target,
                height: sb.target,
                child: Icon(
                  value ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                  color: value ? c.danger : c.inkMuted,
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(label, style: sb.text.label),
                      const SizedBox(height: 2),
                      Text(
                        hint,
                        style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
