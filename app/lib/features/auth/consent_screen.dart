import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../i18n/strings.g.dart';
import 'auth_errors.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';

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
        title: t.auth.consent.title,
        children: [
          Text(t.auth.consent.body(version: version)),
          const SizedBox(height: 16),
          QaId(
            AuthKeys.consentReadPolicy,
            child: OutlinedButton(
              onPressed: () => context.push('/privacy'),
              child: Text(t.auth.consent.read),
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            QaId(
              AuthKeys.error,
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          const SizedBox(height: 12),
          QaId(
            AuthKeys.consentAccept,
            child: FilledButton(
              onPressed: _busy || !reference.hasValue ? null : _accept,
              child: Text(t.auth.consent.accept),
            ),
          ),
          const SizedBox(height: 8),
          QaId(
            AuthKeys.consentLogout,
            child: TextButton(
              onPressed: () => ref.read(sessionProvider.notifier).logout(),
              child: Text(t.auth.consent.logout),
            ),
          ),
        ],
      ),
    );
  }
}
