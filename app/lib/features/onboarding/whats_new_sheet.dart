import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'changelog.dart';
import 'onboarding_controller.dart';
import 'tutorial_chapters.dart';
import 'whats_new_keys.dart';

Future<bool> showWhatsNew(
  BuildContext context, {
  required List<ChangelogEntry> entries,
  required bool canDiscover,
}) async {
  final w = t.whatsNew;
  final result = await showSbSheet<bool>(
    context: context,
    title: entries.length == 1 ? w.sheet_title(version: entries.first.version) : w.sheet_title_many,
    scrollable: false,
    builder: (sheet) => QaId(
      WhatsNewKeys.sheet,
      child: _WhatsNewBody(
        entries: entries,
        canDiscover: canDiscover,
        onDiscover: () => Navigator.of(sheet).pop(true),
        onClose: () => Navigator.of(sheet).pop(false),
      ),
    ),
  );
  return result ?? false;
}

class _WhatsNewBody extends StatelessWidget {
  const _WhatsNewBody({
    required this.entries,
    required this.canDiscover,
    required this.onDiscover,
    required this.onClose,
  });

  final List<ChangelogEntry> entries;
  final bool canDiscover;
  final VoidCallback onDiscover;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final w = t.whatsNew;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(sb.margin, 4, sb.margin, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final entry in entries) ...[
                  if (entries.length > 1)
                    Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 6),
                      child: Semantics(
                        header: true,
                        child: Text(
                          w.version(version: entry.version),
                          style: sb.text.label.copyWith(color: sb.isSun ? c.ink : c.primary),
                        ),
                      ),
                    ),
                  for (final item in entry.items())
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 7, right: 10),
                            child: Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: sb.isSun ? c.ink : c.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                          Expanded(child: Text(item, style: sb.text.body)),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(sb.margin, 4, sb.margin, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (canDiscover)
                SbButton(
                  qaKey: WhatsNewKeys.discover,
                  label: w.discover,
                  leading: const Icon(Icons.explore_outlined),
                  expanded: true,
                  onPressed: onDiscover,
                ),
              SbButton(
                qaKey: WhatsNewKeys.close,
                label: w.close,
                kind: canDiscover ? SbButtonKind.text : SbButtonKind.filled,
                expanded: true,
                onPressed: onClose,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> openWhatsNew(BuildContext context, WidgetRef ref) async {
  final user = ref.read(currentUserProvider);
  final entries = changelogSince(null, ref.read(appVersionProvider));
  final shown = entries.isEmpty ? changelog.reversed.take(1).toList() : entries;
  final versions = {for (final e in shown) e.version};
  final discover = await showWhatsNew(
    context,
    entries: shown,
    canDiscover: user != null && newsChapters(user, versions).isNotEmpty,
  );
  if (discover) ref.read(onboardingProvider.notifier).startNews(versions);
}
