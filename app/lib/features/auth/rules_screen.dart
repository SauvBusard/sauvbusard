import 'package:flutter_riverpod/flutter_riverpod.dart';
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

class RulesList extends ConsumerWidget {
  const RulesList({super.key, this.showVersion = true});

  final bool showVersion;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final version = ref.watch(referenceProvider).value?.termsVersion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showVersion && version != null && version.isNotEmpty) ...[
          QaId(
            AuthKeys.rulesVersion,
            child: Text(
              t.auth.rules.version(version: version),
              style: sb.text.label.copyWith(color: sb.colors.inkMuted),
            ),
          ),
          const SizedBox(height: 12),
        ],
        SbCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < t.auth.rules.items.length; i++) ...[
                if (i > 0)
                  Divider(color: sb.colors.line, height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: sb.colors.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '${i + 1}',
                          style: sb.text.labelSmall.copyWith(
                            color: sb.colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(t.auth.rules.items[i], style: sb.text.body),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class RulesScreen extends StatelessWidget {
  const RulesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return QaId(
      AuthKeys.rulesScreen,
      child: AuthLayout(
        showBack: true,
        headline: t.auth.rules.title,
        children: const [RulesList()],
      ),
    );
  }
}

class TermsScreen extends ConsumerStatefulWidget {
  const TermsScreen({super.key});

  @override
  ConsumerState<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends ConsumerState<TermsScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _accept() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).acceptTerms();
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
    final version = reference.value?.termsVersion ?? '';
    return QaId(
      AuthKeys.termsScreen,
      child: QaId(
        AuthKeys.rulesScreen,
        child: AuthLayout(
          headline: t.auth.terms.title,
          intro: t.auth.terms.body(version: version),
          secondary: SbButton(
            label: t.auth.terms.logout,
            kind: SbButtonKind.text,
            expanded: true,
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            qaKey: AuthKeys.termsLogout,
          ),
          primary: QaId(
            AuthKeys.rulesAccept,
            child: SbButton(
              label: t.auth.terms.accept,
              expanded: true,
              loading: _busy,
              onPressed: reference.hasValue ? _accept : null,
              qaKey: AuthKeys.termsAccept,
            ),
          ),
          children: [
            if (_error != null) ...[
              AuthErrorBox(message: _error!),
              const SizedBox(height: 12),
            ],
            if (reference.hasError)
              AuthErrorBox(message: t.auth.reference_unavailable_terms),
            const RulesList(showVersion: false),
          ],
        ),
      ),
    );
  }
}
