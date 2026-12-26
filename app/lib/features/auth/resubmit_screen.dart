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
import 'identity_fields.dart';

final _pseudonymPattern = RegExp(r'^[A-Za-z0-9_.-]{3,32}$');

class ResubmitScreen extends ConsumerStatefulWidget {
  const ResubmitScreen({super.key});

  @override
  ConsumerState<ResubmitScreen> createState() => _ResubmitScreenState();
}

class _ResubmitScreenState extends ConsumerState<ResubmitScreen> {
  late final IdentityControllers _identity;
  late final TextEditingController _pseudonym;
  late final TextEditingController _displayName;
  late final TextEditingController _note;
  late final String _initialPseudonym;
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
    _initialPseudonym = user?.pseudonym ?? '';
    _pseudonym = TextEditingController(text: _initialPseudonym);
    _displayName = TextEditingController(text: user?.displayName ?? '');
    _note = TextEditingController();
  }

  @override
  void dispose() {
    _identity.dispose();
    _pseudonym.dispose();
    _displayName.dispose();
    _note.dispose();
    super.dispose();
  }

  String? get _pseudonymError => _pseudonymPattern.hasMatch(_pseudonym.text)
      ? null
      : t.auth.register.pseudonym_invalid;

  bool get _valid => _identity.valid && _pseudonymError == null;

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _submitted = true;
      _error = null;
    });
    if (!_valid) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .resubmitRegistration(
            firstName: _identity.firstName.text.trim(),
            lastName: _identity.lastName.text.trim(),
            email: _identity.email.text.trim(),
            pseudonym: _pseudonym.text == _initialPseudonym
                ? null
                : _pseudonym.text,
            displayName: _displayName.text.trim(),
            note: _note.text.trim(),
          );
      if (!mounted) return;
      SbToast.show(context, message: t.auth.pending.resubmitted);
      context.go('/pending');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return QaId(
      AuthKeys.resubmitScreen,
      child: AuthLayout(
        title: t.auth.resubmit.title,
        showBack: true,
        onBack: () => context.go('/pending'),
        primary: SbButton(
          label: t.auth.resubmit.submit,
          expanded: true,
          loading: _busy,
          onPressed: _submit,
          qaKey: AuthKeys.resubmitSubmit,
        ),
        children: [
          IdentityFields(
            controllers: _identity,
            submitted: _submitted,
            enabled: !_busy,
            firstNameKey: AuthKeys.resubmitFirstName,
            lastNameKey: AuthKeys.resubmitLastName,
            emailKey: AuthKeys.resubmitEmail,
            onChanged: () => setState(() {}),
          ),
          gap,
          SbTextField(
            controller: _pseudonym,
            label: t.auth.register.pseudonym,
            helper: t.auth.register.pseudonym_hint,
            errorText: _pseudonymError,
            enabled: !_busy,
            qaKey: AuthKeys.resubmitPseudonym,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() {}),
          ),
          gap,
          SbTextField(
            controller: _displayName,
            label: t.auth.register.display_name,
            enabled: !_busy,
            qaKey: AuthKeys.resubmitDisplayName,
            maxLength: 64,
            textInputAction: TextInputAction.next,
          ),
          gap,
          SbTextField(
            controller: _note,
            label: t.auth.register.note,
            hint: t.auth.register.note_placeholder,
            enabled: !_busy,
            qaKey: AuthKeys.resubmitNote,
            minLines: 3,
            maxLines: 5,
            maxLength: 280,
            counter: true,
          ),
          if (_error != null) ...[
            gap,
            AuthErrorBox(message: _error!, qaKey: AuthKeys.resubmitError),
          ],
        ],
      ),
    );
  }
}
