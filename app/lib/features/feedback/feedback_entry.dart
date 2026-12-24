import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'feedback_keys.dart';

class FeedbackRouteNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

final feedbackRouteProvider = NotifierProvider<FeedbackRouteNotifier, String>(
  FeedbackRouteNotifier.new,
);

List<Widget> feedbackSettingsRow(BuildContext context, WidgetRef ref) => [
  SbListRow(
    qaKey: FeedbackKeys.entry,
    leading: const Icon(Icons.feedback_outlined),
    title: t.feedback.entry,
    subtitle: t.feedback.entry_hint,
    chevron: true,
    onTap: () => openFeedback(context, ref),
  ),
];

Future<void> openFeedback(BuildContext context, WidgetRef ref) async {
  var route = '';
  try {
    route = ref.read(routerProvider).routerDelegate.currentConfiguration.fullPath;
  } on Object {
    route = '';
  }
  ref.read(feedbackRouteProvider.notifier).set(route);
  await context.push('/settings/feedback');
}
