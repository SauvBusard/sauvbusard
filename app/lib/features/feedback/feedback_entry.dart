import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'feedback_keys.dart';
import 'feedback_launch.dart';

List<Widget> feedbackSettingsRow(BuildContext context, WidgetRef ref) {
  final reference = ref.watch(referenceProvider).value;
  if (!feedbackEnabled(reference?.raw)) return const [];
  return [
    SbListRow(
      qaKey: FeedbackKeys.entry,
      leading: const Icon(Icons.feedback_outlined),
      title: t.feedback.entry,
      subtitle: t.feedback.entry_hint,
      chevron: true,
      onTap: () => openFeedback(context, ref),
    ),
  ];
}

Future<void> openFeedbackOrExplain(BuildContext context, WidgetRef ref) async {
  final reference = ref.read(referenceProvider).value;
  if (!feedbackEnabled(reference?.raw)) {
    SbToast.show(context, message: t.feedback.disabled, qaKey: FeedbackKeys.disabled);
    return;
  }
  await openFeedback(context, ref);
}
