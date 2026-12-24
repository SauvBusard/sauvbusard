import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'feedback_entry.dart';
import 'feedback_keys.dart';
import 'feedback_url.dart';

class FeedbackScreen extends ConsumerStatefulWidget {
  const FeedbackScreen({super.key});

  @override
  ConsumerState<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends ConsumerState<FeedbackScreen> {
  final _description = TextEditingController();
  final _steps = TextEditingController();
  var _category = FeedbackCategory.bug;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    _steps.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_description.text.trim().isEmpty) {
      setState(() => _error = t.feedback.description_required);
      return;
    }
    final images = await ref.read(imageDiagnosticsProvider).recent();
    if (!mounted) return;
    final uri = buildFeedbackUri(
      category: _category,
      description: _description.text,
      steps: _steps.text,
      context: {
        ...feedbackContext(route: ref.read(feedbackRouteProvider)),
        if (images.isNotEmpty) 'images': images.join(' | '),
      },
      names: [if (ref.read(currentUserProvider)?.pseudonym case final String p) p],
    );
    final opened = await ref.read(externalNavigatorProvider).open(uri);
    if (!mounted) return;
    setState(() => _error = opened ? null : t.feedback.open_failed);
  }

  @override
  Widget build(BuildContext context) {
    final f = t.feedback;
    final sb = context.sb;
    return QaId(
      FeedbackKeys.screen,
      child: SettingsPage(
        title: f.title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SbGroupHeader(label: f.category),
            const SizedBox(height: 8),
            SbSegmented<FeedbackCategory>(
              qaKey: FeedbackKeys.category,
              groupLabel: f.category,
              value: _category,
              onChanged: (v) => setState(() => _category = v),
              optionQaKey: (choice) => switch (choice.value) {
                FeedbackCategory.bug => FeedbackKeys.categoryBug,
                FeedbackCategory.idea => FeedbackKeys.categoryIdea,
              },
              choices: [
                SbChoice(value: FeedbackCategory.bug, label: f.category_bug),
                SbChoice(value: FeedbackCategory.idea, label: f.category_idea),
              ],
            ),
            const SizedBox(height: 16),
            SbTextField(
              qaKey: FeedbackKeys.description,
              controller: _description,
              label: f.description,
              minLines: 4,
              maxLines: 10,
              maxLength: feedbackMaxDescription,
              counter: true,
              keyboardType: TextInputType.multiline,
            ),
            const SizedBox(height: 12),
            SbTextField(
              qaKey: FeedbackKeys.steps,
              controller: _steps,
              label: f.steps,
              minLines: 2,
              maxLines: 6,
              maxLength: feedbackMaxSteps,
              keyboardType: TextInputType.multiline,
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              InlineError(message: _error!, qaKey: FeedbackKeys.error),
              const SizedBox(height: 12),
            ],
            SbCard(
              qaKey: FeedbackKeys.publicNotice,
              tone: SbTone.warning,
              child: Text(f.public_notice, style: sb.text.body),
            ),
            const SizedBox(height: 12),
            SbButton(
              qaKey: FeedbackKeys.open,
              label: f.open_github,
              expanded: true,
              leading: const Icon(Icons.open_in_new_rounded),
              onPressed: _open,
            ),
          ],
        ),
      ),
    );
  }
}
