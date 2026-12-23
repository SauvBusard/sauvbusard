import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'field_help.dart';
import 'glossary_data.dart';
import 'glossary_keys.dart';

class GlossaryScreen extends StatefulWidget {
  const GlossaryScreen({super.key});

  @override
  State<GlossaryScreen> createState() => _GlossaryScreenState();
}

class _GlossaryScreenState extends State<GlossaryScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final sections = filterGlossary(buildGlossary(), _query);
    return QaId(
      GlossaryKeys.screen,
      child: SettingsPage(
        title: t.glossary.title,
        scrollable: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 8),
              child: SbTextField(
                qaKey: GlossaryKeys.search,
                hint: t.glossary.search,
                label: t.glossary.search_label,
                onChanged: (v) => setState(() => _query = v),
                suffix: Icon(Icons.search_rounded, color: sb.colors.inkMuted),
              ),
            ),
            Expanded(
              child: sections.isEmpty
                  ? SbEmptyState(
                      qaKey: GlossaryKeys.empty,
                      icon: Icons.search_off_rounded,
                      title: t.glossary.empty_title,
                      message: t.glossary.empty_hint,
                    )
                  : ListView(
                      padding: EdgeInsets.fromLTRB(sb.margin, 8, sb.margin, 32),
                      children: [
                        if (_query.trim().isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: Text(
                              t.glossary.intro,
                              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                            ),
                          ),
                        for (final section in sections)
                          SettingsGroup(
                            title: section.title,
                            children: [
                              for (final e in section.entries)
                                sbQa(
                                  GlossaryKeys.entry(e.id),
                                  Padding(
                                    padding: EdgeInsets.fromLTRB(sb.margin, 4, sb.margin, 12),
                                    child: GlossaryOptionLine(
                                      label: e.label,
                                      code: e.code,
                                      help: e.help.isEmpty ? null : e.help,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
