import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'glossary_data.dart';
import 'glossary_keys.dart';

class FieldHelpButton extends StatelessWidget {
  const FieldHelpButton({super.key, required this.qaKey, required this.fieldId});

  final String qaKey;
  final String fieldId;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return sbQa(
      // ignore: unnecessary_brace_in_string_interps
      '${qaKey}.help',
      SbPressable(
        onTap: () => showFieldHelp(context, fieldId),
        radius: 24,
        semanticLabel: t.glossary.help_button(field: glossaryFieldLabel(fieldId)),
        excludeChildSemantics: true,
        child: SizedBox(
          width: sb.target,
          height: sb.target,
          child: Center(
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: sb.colors.lineStrong, width: sb.borderWidth),
              ),
              child: Icon(Icons.question_mark_rounded, size: 18, color: sb.colors.ink),
            ),
          ),
        ),
      ),
    );
  }
}

class FieldHelpText extends StatelessWidget {
  const FieldHelpText({super.key, required this.fieldId});

  final String fieldId;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        glossaryFieldHelp(fieldId),
        style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
      ),
    );
  }
}

Future<void> showFieldHelp(BuildContext context, String fieldId) {
  final router = GoRouter.maybeOf(context);
  return showSbSheet<void>(
    context: context,
    title: glossaryFieldLabel(fieldId),
    builder: (sheetContext) => _FieldHelpBody(
      fieldId: fieldId,
      onGlossary: () {
        Navigator.of(sheetContext).pop();
        router?.push('/settings/glossary');
      },
    ),
  );
}

class _FieldHelpBody extends StatelessWidget {
  const _FieldHelpBody({required this.fieldId, required this.onGlossary});

  final String fieldId;
  final VoidCallback onGlossary;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final list = glossaryListOfField(fieldId);
    return sbQa(
      GlossaryKeys.helpSheet,
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(glossaryFieldHelp(fieldId), style: sb.text.body),
          if (list != null) ...[
            const SizedBox(height: 16),
            Semantics(
              header: true,
              child: Text(t.glossary.help_choices, style: sb.text.titleSmall),
            ),
            for (final code in list.codes)
              GlossaryOptionLine(
                label: list.label(code),
                code: glossaryOptionCode(list.id, code),
                help: glossaryOptionHelp(list.id, code),
              ),
          ],
          const SizedBox(height: 20),
          SbButton(
            qaKey: GlossaryKeys.helpGlossary,
            label: t.glossary.help_glossary,
            kind: SbButtonKind.outline,
            leading: const Icon(Icons.menu_book_outlined),
            expanded: true,
            onPressed: onGlossary,
          ),
        ],
      ),
    );
  }
}

class GlossaryOptionLine extends StatelessWidget {
  const GlossaryOptionLine({super.key, required this.label, this.code, this.help});

  final String label;
  final String? code;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final muted = sb.colors.inkMuted;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: label,
                    style: sb.text.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (code != null)
                    TextSpan(
                      text: '  $code',
                      style: sb.text.caption.copyWith(color: muted),
                    ),
                ],
              ),
            ),
            if (help != null)
              Text(help!, style: sb.text.bodySmall.copyWith(color: muted)),
          ],
        ),
      ),
    );
  }
}
