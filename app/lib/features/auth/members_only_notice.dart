import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';

class MembersOnlyNotice extends StatelessWidget {
  const MembersOnlyNotice({super.key, required this.qaKey});

  final String qaKey;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return QaId(
      qaKey,
      child: SbCard(
        tone: SbTone.info,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(t.auth.members_only.title, style: sb.text.titleSmall),
            ),
            const SizedBox(height: 4),
            Text(
              t.auth.members_only.body,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
          ],
        ),
      ),
    );
  }
}
