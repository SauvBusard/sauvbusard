import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

final _pseudonymPattern = RegExp(r'^[A-Za-z0-9_.-]{3,32}$');

class EditProfileDialog extends ConsumerStatefulWidget {
  const EditProfileDialog({super.key});

  @override
  ConsumerState<EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends ConsumerState<EditProfileDialog> {
  late final TextEditingController _pseudonym;
  late final TextEditingController _displayName;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _pseudonym = TextEditingController(text: user?.pseudonym ?? '');
    _displayName = TextEditingController(text: user?.displayName ?? '');
  }

  @override
  void dispose() {
    _pseudonym.dispose();
    _displayName.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final pseudonym = _pseudonym.text.trim();
    if (!_pseudonymPattern.hasMatch(pseudonym)) {
      setState(() => _error = t.settings.profile.pseudonym_invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final display = _displayName.text.trim();
      final Response<dynamic> response;
      try {
        response = await ref
            .read(dioProvider)
            .patch<dynamic>(
              '/me',
              data: {
                'pseudonym': pseudonym,
                'display_name': display.isEmpty ? null : display,
              },
            );
      } on DioException catch (e) {
        throw apiExceptionFromDio(e);
      }
      final status = response.statusCode ?? 0;
      if (status < 200 || status >= 300) {
        throw apiExceptionFromResponse(response);
      }
      await ref.read(sessionProvider.notifier).refreshMe();
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isNetwork
            ? t.common.error_network
            : e.code == 'pseudonym_taken'
            ? t.settings.profile.pseudonym_taken
            : t.common.error_generic;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(t.settings.profile.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          QaId(
            SettingsKeys.editProfilePseudonym,
            child: TextField(
              controller: _pseudonym,
              decoration: InputDecoration(
                labelText: t.settings.profile.pseudonym,
              ),
            ),
          ),
          const SizedBox(height: 12),
          QaId(
            SettingsKeys.editProfileDisplayName,
            child: TextField(
              controller: _displayName,
              decoration: InputDecoration(
                labelText: t.settings.profile.display_name,
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            QaId(
              SettingsKeys.editProfileError,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ],
        ],
      ),
      actions: [
        QaId(
          SettingsKeys.editProfileCancel,
          child: TextButton(
            onPressed: _busy ? null : () => Navigator.of(context).pop(false),
            child: Text(t.common.cancel),
          ),
        ),
        QaId(
          SettingsKeys.editProfileSave,
          child: FilledButton(
            onPressed: _busy ? null : _save,
            child: Text(t.settings.profile.save),
          ),
        ),
      ],
    );
  }
}
