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
}) => showSbSheet<String>(
  context: context,
  title: title,
  builder: (_) => _ReasonBody(body: body, confirmLabel: confirmLabel),
);

class _ReasonBody extends StatefulWidget {
  const _ReasonBody({required this.body, required this.confirmLabel});

  final String body;
  final String confirmLabel;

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
            label: r.field,
            helper: r.help,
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
            onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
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
