import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';
import 'auth_widgets.dart';

class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).acceptConsent();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = authErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reference = ref.watch(referenceProvider);
    final version = reference.value?.privacyPolicyVersion ?? '';
    return QaId(
      AuthKeys.consentScreen,
      child: AuthLayout(
        headline: t.auth.consent.title,
        intro: t.auth.consent.body(version: version),
        secondary: SbButton(
          label: t.auth.consent.logout,
          kind: SbButtonKind.text,
          expanded: true,
          onPressed: () => ref.read(sessionProvider.notifier).logout(),
          qaKey: AuthKeys.consentLogout,
        ),
        primary: SbButton(
          label: t.auth.consent.accept,
          expanded: true,
          loading: _busy,
          onPressed: reference.hasValue ? _accept : null,
          qaKey: AuthKeys.consentAccept,
        ),
        children: [
          if (_error != null) ...[
            AuthErrorBox(message: _error!),
            const SizedBox(height: 12),
          ],
          if (reference.hasError) ...[
            AuthErrorBox(message: t.auth.reference_unavailable),
            const SizedBox(height: 12),
          ],
          SbButton(
            label: t.auth.consent.read,
            kind: SbButtonKind.outline,
            expanded: true,
            onPressed: () => context.push('/privacy'),
            qaKey: AuthKeys.consentReadPolicy,
          ),
        ],
      ),
    );
  }
}
