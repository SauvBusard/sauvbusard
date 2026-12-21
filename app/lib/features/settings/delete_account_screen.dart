import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _password = TextEditingController();
  String _mode = 'anonymise';
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy || _password.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref
          .read(apiClientProvider)
          .delete(
            '/me',
            (_) {},
            body: {'password': _password.text, 'observations': _mode},
          );
      await ref.read(sessionProvider.notifier).accountDeleted();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isNetwork
            ? t.common.error_network
            : (e.code == 'invalid_credentials' || e.status == 401)
            ? t.settings.delete.wrong_password
            : t.common.error_generic;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return QaId(
      SettingsKeys.deleteScreen,
      child: Scaffold(
        appBar: AppBar(title: Text(t.settings.delete_title)),
        body: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text(t.settings.delete.intro),
            const SizedBox(height: 16),
            RadioGroup<String>(
              groupValue: _mode,
              onChanged: (v) => setState(() => _mode = v ?? _mode),
              child: Column(
                children: [
                  QaId(
                    SettingsKeys.deleteModeAnonymise,
                    child: RadioListTile<String>(
                      value: 'anonymise',
                      title: Text(t.settings.delete.anonymise),
                      subtitle: Text(t.settings.delete.anonymise_hint),
                    ),
                  ),
                  QaId(
                    SettingsKeys.deleteModeDelete,
                    child: RadioListTile<String>(
                      value: 'delete',
                      title: Text(t.settings.delete.delete_all),
                      subtitle: Text(t.settings.delete.delete_all_hint),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            QaId(
              SettingsKeys.deletePassword,
              child: TextField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: t.settings.delete.password,
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _confirm(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              QaId(
                SettingsKeys.deleteError,
                child: Text(
                  _error!,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            ],
            const SizedBox(height: 24),
            QaId(
              SettingsKeys.deleteConfirm,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: theme.colorScheme.error,
                  foregroundColor: theme.colorScheme.onError,
                ),
                onPressed: _busy || _password.text.isEmpty ? null : _confirm,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(t.settings.delete.confirm),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
