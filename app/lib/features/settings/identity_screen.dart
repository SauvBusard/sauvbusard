import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../auth/identity_fields.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

class IdentityScreen extends ConsumerStatefulWidget {
  const IdentityScreen({super.key});

  @override
  ConsumerState<IdentityScreen> createState() => _IdentityScreenState();
}

class _IdentityScreenState extends ConsumerState<IdentityScreen> {
  late final IdentityControllers _identity;
  bool _submitted = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(currentUserProvider);
    _identity = IdentityControllers(
      firstName: user?.firstName,
      lastName: user?.lastName,
      email: user?.email,
    );
  }

  @override
  void dispose() {
    _identity.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_identity.valid) return;
    setState(() => _busy = true);
    try {
      final me = await ref.read(apiClientProvider).updateMe({
        'first_name': _identity.firstName.text.trim(),
        'last_name': _identity.lastName.text.trim(),
        'email': _identity.email.text.trim(),
      });
      ref.read(sessionProvider.notifier).updateUser(me);
      if (!mounted) return;
      SbToast.show(context, message: t.settings.identity.saved);
      leaveTo(context, '/settings');
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e.isNetwork
            ? t.common.error_network
            : e.code == 'email_taken'
            ? t.auth.register.email_taken
            : e.code == 'validation'
            ? t.auth.register.email_invalid
            : t.common.error_generic;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = t.settings.identity;
    return QaId(
      SettingsKeys.identityScreen,
      child: SettingsPage(
        title: s.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IdentityFields(
              controllers: _identity,
              submitted: _submitted,
              enabled: !_busy,
              firstNameKey: SettingsKeys.identityFirstName,
              lastNameKey: SettingsKeys.identityLastName,
              emailKey: SettingsKeys.identityEmail,
              onChanged: () => setState(() {}),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InlineError(message: _error!, qaKey: SettingsKeys.identityError),
            ],
            const SizedBox(height: 24),
            SbButton(
              qaKey: SettingsKeys.identitySave,
              label: s.save,
              expanded: true,
              loading: _busy,
              onPressed: _save,
            ),
            const SizedBox(height: 8),
            SbButton(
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
