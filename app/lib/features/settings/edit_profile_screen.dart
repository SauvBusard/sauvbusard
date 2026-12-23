import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

final _pseudonymPattern = RegExp(r'^[A-Za-z0-9_.-]{3,32}$');
final _volunteerPattern = RegExp(r'^[0-9]{1,10}$');

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  late final TextEditingController _pseudonym;
  late final TextEditingController _displayName;
  late final TextEditingController _volunteer;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _pseudonym = TextEditingController(text: user?.pseudonym ?? '');
    _displayName = TextEditingController(text: user?.displayName ?? '');
    _volunteer = TextEditingController(text: user?.nationalVolunteerId ?? '');
  }

  @override
  void dispose() {
    _pseudonym.dispose();
    _displayName.dispose();
    _volunteer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final pseudonym = _pseudonym.text.trim();
    if (!_pseudonymPattern.hasMatch(pseudonym)) {
      setState(() => _error = t.settings.profile.pseudonym_invalid);
      return;
    }
    final volunteer = _volunteer.text.trim();
    if (volunteer.isNotEmpty && !_volunteerPattern.hasMatch(volunteer)) {
      setState(() => _error = t.settings.profile.national_volunteer_id_invalid);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final display = _displayName.text.trim();
      final me = await ref.read(apiClientProvider).updateMe({
        'pseudonym': pseudonym,
        'display_name': display.isEmpty ? null : display,
        'national_volunteer_id': volunteer.isEmpty ? null : volunteer,
      });
      ref.read(sessionProvider.notifier).updateUser(me);
      if (!mounted) return;
      SbToast.show(context, message: t.settings.profile.saved);
      leaveTo(context, '/settings');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isNetwork
            ? t.common.error_network
            : e.code == 'pseudonym_taken'
            ? t.settings.profile.pseudonym_taken
            : e.code == 'validation' &&
                  (e.problem?.errors.any((f) => f.field == 'national_volunteer_id') ?? false)
            ? t.settings.profile.national_volunteer_id_invalid
            : e.code == 'validation'
            ? t.settings.profile.pseudonym_invalid
            : t.common.error_generic;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = t.settings.profile;
    return QaId(
      SettingsKeys.editProfileScreen,
      child: SettingsPage(
        title: p.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SbTextField(
              qaKey: SettingsKeys.editProfilePseudonym,
              controller: _pseudonym,
              label: p.pseudonym,
              helper: p.pseudonym_hint,
              maxLength: 32,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
            ),
            const SizedBox(height: 12),
            SbTextField(
              qaKey: SettingsKeys.editProfileDisplayName,
              controller: _displayName,
              label: p.display_name,
              maxLength: 64,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            SbTextField(
              qaKey: SettingsKeys.editProfileNationalVolunteerId,
              controller: _volunteer,
              label: p.national_volunteer_id,
              helper: p.national_volunteer_id_hint,
              maxLength: 10,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(message: _error!, qaKey: SettingsKeys.editProfileError),
            ],
            const SizedBox(height: 24),
            SbButton(
              qaKey: SettingsKeys.editProfileSave,
              label: p.save,
              expanded: true,
              loading: _busy,
              onPressed: _save,
            ),
            const SizedBox(height: 8),
            SbButton(
              qaKey: SettingsKeys.editProfileCancel,
              label: t.common.cancel,
              kind: SbButtonKind.text,
              expanded: true,
              onPressed: _busy ? null : () => context.pop(),
            ),
          ],
        ),
      ),
    );
  }
}
