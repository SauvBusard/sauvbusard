import 'package:material_ui/material_ui.dart';

import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'admin_keys.dart';

const reasonMaxLength = 280;

Future<String?> showReasonSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  bool mandatory = false,
}) => showSbSheet<String>(
  context: context,
  title: title,
  builder: (_) => _ReasonBody(body: body, confirmLabel: confirmLabel, mandatory: mandatory),
);

class _ReasonBody extends StatefulWidget {
  const _ReasonBody({required this.body, required this.confirmLabel, required this.mandatory});

  final String body;
  final String confirmLabel;
  final bool mandatory;

  @override
  State<_ReasonBody> createState() => _ReasonBodyState();
}

class _ReasonBodyState extends State<_ReasonBody> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final r = t.admin.reason;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        sb.margin,
        0,
        sb.margin,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.body, style: sb.text.body),
          const SizedBox(height: 16),
          SbTextField(
            qaKey: AdminKeys.reasonField,
            controller: _controller,
            label: widget.mandatory ? r.field_required : r.field,
            helper: widget.mandatory ? r.help_required : r.help,
            onChanged: (_) => setState(() {}),
            maxLength: reasonMaxLength,
            minLines: 2,
            maxLines: 4,
          ),
          const SizedBox(height: 16),
          SbButton(
            qaKey: AdminKeys.reasonConfirm,
            label: widget.confirmLabel,
            kind: SbButtonKind.danger,
            expanded: true,
            onPressed: widget.mandatory && _controller.text.trim().isEmpty
                ? null
                : () => Navigator.of(context).pop(_controller.text.trim()),
          ),
          const SizedBox(height: 8),
          SbButton(
            qaKey: AdminKeys.reasonCancel,
            label: r.cancel,
            kind: SbButtonKind.outline,
            expanded: true,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}
