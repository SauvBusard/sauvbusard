import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../i18n/strings.g.dart';
import 'auth_keys.dart';

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reference = ref.watch(referenceProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.privacy.title)),
      body: QaId(
        AuthKeys.privacyScreen,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            reference.when(
              data: (ref) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QaId(
                    AuthKeys.privacyPolicyVersion,
                    child: Text(
                      t.privacy.version(version: ref.privacyPolicyVersion),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(t.privacy.controller, style: theme.textTheme.labelLarge),
                  QaId(
                    AuthKeys.privacyController,
                    child: SelectableText(ref.dataController),
                  ),
                  const SizedBox(height: 12),
                  Text(t.privacy.contact, style: theme.textTheme.labelLarge),
                  QaId(
                    AuthKeys.privacyContact,
                    child: SelectableText(ref.privacyContactEmail),
                  ),
                ],
              ),
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Text(t.privacy.loading_error),
            ),
            const SizedBox(height: 24),
            for (final section in t.privacy.sections) ...[
              Text(section.title, style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(section.body),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }
}
