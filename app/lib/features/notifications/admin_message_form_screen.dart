import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/problem.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../admin/admin_common.dart';
import '../admin/role_control.dart';
import '../settings/settings_page.dart';
import 'notifications_keys.dart';
import 'notifications_models.dart';
import 'notifications_repository.dart';

const messageTitleMax = 60;
const messageBodyMax = 300;

String adminMessageErrorText(Object error) {
  final e = t.admin.messages.errors;
  if (error is! ApiException) return e.generic;
  if (error.isNetwork) return e.network;
  return switch (error.code) {
    'notification_duplicate' => e.duplicate,
    'rate_limited' => e.rate_limited,
    'validation' => e.validation,
    'mfa_enrolment_required' => e.mfa,
    _ => e.generic,
  };
}

class AdminMessageFormScreen extends ConsumerStatefulWidget {
  const AdminMessageFormScreen({super.key});

  @override
  ConsumerState<AdminMessageFormScreen> createState() => _AdminMessageFormScreenState();
}

class _AdminMessageFormScreenState extends ConsumerState<AdminMessageFormScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _grades = <String>{};
  String? _id;
  String? _idSignature;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _title.addListener(_changed);
    _body.addListener(_changed);
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  void _changed() => setState(() {});

  bool get _ready => _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  List<String> get _selected => [for (final g in adminRoleCodes) if (_grades.contains(g)) g];

  String get _signature => '${_title.text.trim()}\u0000${_body.text.trim()}\u0000${_selected.join(',')}';

  Future<void> _preview() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final NotificationPreview preview;
    try {
      preview = await ref.read(notificationsRepositoryProvider).preview(grades: _selected);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    final confirmed = await showSbSheet<bool>(
      context: context,
      title: t.admin.messages.preview.title,
      builder: (_) => _PreviewSheet(preview: preview),
    );
    if (confirmed == true && mounted) await _send();
  }

  Future<void> _send() async {
    if (_idSignature != _signature) {
      _id = const Uuid().v7();
      _idSignature = _signature;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(notificationsRepositoryProvider).send(
        id: _id!,
        title: _title.text.trim(),
        body: _body.text.trim(),
        grades: _selected,
      );
      if (mounted) leaveTo(context, '/admin/messages');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e;
        });
      }
    }
  }

  void _toggleGrade(String grade, bool on) => setState(() {
    on ? _grades.add(grade) : _grades.remove(grade);
  });

  @override
  Widget build(BuildContext context) {
    final f = t.admin.messages.form;
    final sb = context.sb;
    final error = _error;
    return AdminPage(
      title: f.title,
      qaKey: NotificationsKeys.adminScreen,
      parent: '/admin/messages',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbTextField(
            qaKey: NotificationsKeys.formTitle,
            controller: _title,
            label: f.title_label,
            maxLength: messageTitleMax,
            counter: true,
            enabled: !_busy,
            textInputAction: TextInputAction.next,
          ),
          const SizedBox(height: 16),
          SbTextField(
            qaKey: NotificationsKeys.formBody,
            controller: _body,
            label: f.body_label,
            maxLength: messageBodyMax,
            counter: true,
            minLines: 4,
            maxLines: 8,
            enabled: !_busy,
          ),
          const SizedBox(height: 8),
          QaId(
            NotificationsKeys.formHint,
            child: Text(f.hint, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
          ),
          const SizedBox(height: 24),
          Text(f.audience, style: sb.text.label),
          const SizedBox(height: 8),
          SettingsGroup(
            children: [
              SbListRow(
                qaKey: NotificationsKeys.formAudienceAll,
                title: t.admin.messages.audience_all,
                switchValue: _grades.isEmpty,
                onSwitch: _busy ? null : (on) => on ? setState(_grades.clear) : null,
              ),
              for (final grade in adminRoleCodes)
                SbListRow(
                  qaKey: NotificationsKeys.formAudience(grade),
                  title: roleLabel(grade),
                  switchValue: _grades.contains(grade),
                  onSwitch: _busy ? null : (on) => _toggleGrade(grade, on),
                ),
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InlineError(
                message: adminMessageErrorText(error),
                qaKey: NotificationsKeys.adminError,
              ),
            ),
          SbButton(
            qaKey: NotificationsKeys.formPreview,
            label: f.preview,
            expanded: true,
            loading: _busy,
            onPressed: _ready ? _preview : null,
          ),
        ],
      ),
    );
  }
}

class _PreviewSheet extends StatelessWidget {
  const _PreviewSheet({required this.preview});

  final NotificationPreview preview;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final p = t.admin.messages.preview;
    return QaId(
      NotificationsKeys.previewSheet,
      child: Padding(
        padding: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QaId(
              NotificationsKeys.previewCounts,
              child: Text(
                p.counts(accounts: preview.targetedAccounts, devices: preview.devicesTargeted),
                style: sb.text.body,
              ),
            ),
            const SizedBox(height: 16),
            SbButton(
              qaKey: NotificationsKeys.previewSend,
              label: p.send,
              expanded: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
            const SizedBox(height: 8),
            SbButton(
              qaKey: NotificationsKeys.previewCancel,
              label: p.cancel,
              kind: SbButtonKind.outline,
              expanded: true,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}
