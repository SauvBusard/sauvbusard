import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'auth_keys.dart';
import 'auth_layout.dart';

class PrivacyScreen extends ConsumerWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reference = ref.watch(referenceProvider);
    final sb = context.sb;
    return QaId(
      AuthKeys.privacyScreen,
      child: AuthLayout(
        showBack: true,
        headline: t.privacy.title,
        children: [
          reference.when(
            data: (data) => SbCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  QaId(
                    AuthKeys.privacyPolicyVersion,
                    child: Text(
                      t.privacy.version(version: data.privacyPolicyVersion),
                      style: sb.text.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SbFact(
                    label: t.privacy.controller,
                    value: data.dataController,
                    qaKey: AuthKeys.privacyController,
                  ),
                  const SizedBox(height: 12),
                  SbFact(
                    label: t.privacy.contact,
                    value: data.privacyContactEmail,
                    qaKey: AuthKeys.privacyContact,
                  ),
                ],
              ),
            ),
            loading: () => const SbSkeleton(kind: SbSkeletonKind.card),
            error: (_, _) => Text(
              t.privacy.loading_error,
              style: sb.text.body.copyWith(color: sb.colors.danger),
            ),
          ),
          const SizedBox(height: 24),
          for (final section in t.privacy.sections) ...[
            Text(section.title, style: sb.text.titleSmall),
            const SizedBox(height: 4),
            Text(section.body, style: sb.text.body),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }
}
