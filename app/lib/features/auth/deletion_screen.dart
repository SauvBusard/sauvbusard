import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';

class DeletionScreen extends ConsumerStatefulWidget {
  const DeletionScreen({super.key});

  @override
  ConsumerState<DeletionScreen> createState() => _DeletionScreenState();
}

class _DeletionScreenState extends ConsumerState<DeletionScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _cancel() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).cancelDeletion();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _eraseNow() async {
    final user = ref.read(currentUserProvider);
    final confirmed = await showSbConfirm(
      context: context,
      title: t.auth.deletion.now_title,
      message: t.auth.deletion.now_message,
      confirmLabel: t.auth.deletion.now_confirm,
      cancelLabel: t.common.cancel,
      destructive: true,
      confirmQaKey: AuthKeys.deletionNowDialogConfirm,
      cancelQaKey: AuthKeys.deletionNowDialogCancel,
    );
    if (!confirmed || !mounted) return;
    final done = await showSbSheet<bool>(
      context: context,
      title: t.auth.deletion.password_title,
      builder: (_) => _EraseForm(
        needsCode: user?.totpEnabled ?? false,
        onSubmit: (password, code) async {
          try {
            await ref
                .read(apiClientProvider)
                .confirmDeletion(password: password, code: code);
            return null;
          } catch (e) {
            return authErrorMessage(e);
          }
        },
      ),
    );
    if (done == true) {
      await ref.read(sessionProvider.notifier).accountDeleted();
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(currentUserProvider);
    final now = ref.watch(clockProvider).now();
    return DeletionView(
      due: user?.deletionDueAt?.toLocal(),
      now: now,
      busy: _busy,
      error: _error,
      onCancel: _cancel,
      onEraseNow: _eraseNow,
      onLogout: () => ref.read(sessionProvider.notifier).logout(),
    );
  }
}

class DeletionView extends StatelessWidget {
  const DeletionView({
    super.key,
    required this.due,
    required this.now,
    required this.onCancel,
    required this.onEraseNow,
    required this.onLogout,
    this.busy = false,
    this.error,
  });

  final DateTime? due;
  final DateTime now;
  final bool busy;
  final String? error;
  final VoidCallback onCancel;
  final VoidCallback onEraseNow;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final due = this.due;
    String? remaining;
    if (due != null) {
      final days = (due.difference(now).inHours / 24).ceil();
      remaining = days <= 0
          ? t.auth.deletion.last_day
          : days == 1
          ? t.auth.deletion.day_left
          : t.auth.deletion.days_left(count: days);
    }
    return QaId(
      AuthKeys.deletionScreen,
      child: AuthLayout(
        headline: t.auth.deletion.title,
        primary: SbButton(
          label: t.auth.deletion.cancel,
          expanded: true,
          loading: busy,
          onPressed: onCancel,
          qaKey: AuthKeys.deletionCancel,
        ),
        children: [
          SbCard(
            tone: SbTone.warning,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (due != null)
                  QaId(
                    AuthKeys.deletionDueDate,
                    child: Text(
                      t.auth.deletion.due(date: SbFormat.longDate(due)),
                      style: sb.text.titleSmall.copyWith(
                        color: c.onWarningContainer,
                      ),
                    ),
                  ),
                if (remaining != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    remaining,
                    style: sb.text.bodySmall.copyWith(
                      color: c.onWarningContainer,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t.auth.deletion.body,
            style: sb.text.body.copyWith(color: c.inkMuted),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            AuthErrorBox(message: error!),
          ],
          const SizedBox(height: 24),
          SbButton(
            label: t.auth.deletion.now,
            kind: SbButtonKind.dangerOutline,
            expanded: true,
            onPressed: onEraseNow,
            qaKey: AuthKeys.deletionNow,
          ),
          const SizedBox(height: 8),
          Center(
            child: SbButton(
              label: t.auth.deletion.logout,
              kind: SbButtonKind.text,
              onPressed: onLogout,
              qaKey: AuthKeys.deletionLogout,
            ),
          ),
        ],
      ),
    );
  }
}

class _EraseForm extends StatefulWidget {
  const _EraseForm({required this.needsCode, required this.onSubmit});

  final bool needsCode;
  final Future<String?> Function(String password, String? code) onSubmit;

  @override
  State<_EraseForm> createState() => _EraseFormState();
}

class _EraseFormState extends State<_EraseForm> {
  final _password = TextEditingController();
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_password.text.isEmpty) {
      setState(() => _error = t.auth.deletion.password_required);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onSubmit(
      _password.text,
      widget.needsCode ? _code.text.trim() : null,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbTextField(
            controller: _password,
            label: t.auth.deletion.password,
            qaKey: AuthKeys.deletionPassword,
            obscure: true,
            showLabel: t.auth.login.show_password,
            hideLabel: t.auth.login.hide_password,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _submit(),
          ),
          if (widget.needsCode) ...[
            const SizedBox(height: 12),
            SbTextField(
              controller: _code,
              label: t.auth.deletion.code,
              qaKey: AuthKeys.deletionCode,
              mono: true,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              onSubmitted: (_) => _submit(),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 12),
            AuthErrorBox(message: _error!),
          ],
          const SizedBox(height: 16),
          SbButton(
            label: t.auth.deletion.now_confirm,
            kind: SbButtonKind.danger,
            expanded: true,
            loading: _busy,
            onPressed: _submit,
            qaKey: AuthKeys.deletionNowConfirm,
          ),
        ],
      ),
    );
  }
}
