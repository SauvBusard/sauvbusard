import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart' show InlineError;
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_models.dart';
import 'admin_report_labels.dart';
import 'admin_report_thumb.dart';
import 'admin_repository.dart';
import 'reason_sheet.dart';

class AdminReportDetailScreen extends ConsumerStatefulWidget {
  const AdminReportDetailScreen({super.key, required this.group});

  final AdminReportGroup group;

  @override
  ConsumerState<AdminReportDetailScreen> createState() => _AdminReportDetailScreenState();
}

class _AdminReportDetailScreenState extends ConsumerState<AdminReportDetailScreen> {
  final _note = TextEditingController();
  late String _reason = widget.group.dominantReason;
  Object? _error;
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickReason() async {
    final picked = await showSbOptionSheet<String>(
      context: context,
      title: t.admin.report.reason,
      qaKey: AdminKeys.reportReason,
      selected: _reason,
      options: [
        for (final code in reportReasonCodes)
          SbOption(value: code, label: reportReasonLabel(code), code: code),
      ],
    );
    if (picked != null && mounted) setState(() => _reason = picked);
  }

  Future<void> _decide(String decision) async {
    if (_busy) return;
    final r = t.admin.report;
    final group = widget.group;
    final confirmed = await showSbConfirm(
      context: context,
      title: r.decision_title[decision] ?? decision,
      message: reportEffectText(decision, group, _reason),
      confirmLabel: r.confirm,
      cancelLabel: r.cancel,
      destructive: decision != 'dismiss',
      confirmQaKey: AdminKeys.reportConfirm,
      cancelQaKey: AdminKeys.reportCancel,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final resolved = await ref
          .read(adminRepositoryProvider)
          .resolveReports(group, decision: decision, reason: _reason, note: _note.text.trim());
      if (mounted) context.pop(resolved);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final group = widget.group;
    final sb = context.sb;
    final a = t.admin.reports_screen;
    final r = t.admin.report;
    final type = group.targetType;
    final id = group.targetId;
    final now = ref.read(clockProvider).now();
    final error = _error;
    return AdminPage(
      title: r.title,
      qaKey: AdminKeys.reportDetail,
      parent: '/admin/reports',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SbCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                QaId(AdminKeys.reportPreview, child: ReportThumb(group: group, size: 96)),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reportKindLabel(type),
                        style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
                      ),
                      Text(group.targetLabel, style: sb.text.title),
                      const SizedBox(height: 4),
                      Text(
                        reportAuthorLine(group),
                        style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          if (group.isOpen)
                            QaId(
                              AdminKeys.reportAge(type, id),
                              child: Text(reportAgeText(group, now), style: sb.text.label),
                            )
                          else
                            SbStatusPill(
                              qaKey: AdminKeys.reportState(type, id),
                              label: a.state[group.status] ?? group.status,
                              tone: group.status == 'actioned' ? SbTone.success : SbTone.neutral,
                            ),
                          if (group.underReview)
                            SbStatusPill(
                              qaKey: AdminKeys.reportUnderReview(type, id),
                              label: a.under_review,
                              tone: SbTone.warning,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (group.underReview)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(r.review, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
            ),
          const SizedBox(height: 24),
          Semantics(
            header: true,
            child: Text('${r.reports_title} (${group.reports.length})', style: sb.text.label),
          ),
          const SizedBox(height: 8),
          QaId(
            AdminKeys.reportReporters(type, id),
            child: SbCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < group.reports.length; i++) ...[
                    if (i > 0) const SizedBox(height: 12),
                    _ReportLine(report: group.reports[i]),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          if (!group.isOpen && group.decision != null)
            QaId(
              AdminKeys.reportResolution(type, id),
              child: Text(reportRecap(group), style: sb.text.body),
            ),
          if (group.isOpen) ...[
            Semantics(header: true, child: Text(r.decision, style: sb.text.label)),
            const SizedBox(height: 8),
            SbPickerField(
              qaKey: AdminKeys.reportReason,
              label: r.reason,
              value: reportReasonLabel(_reason),
              onTap: _busy ? null : _pickReason,
            ),
            const SizedBox(height: 4),
            Text(r.reason_help, style: sb.text.caption.copyWith(color: sb.colors.inkMuted)),
            const SizedBox(height: 12),
            SbTextField(
              qaKey: AdminKeys.reportNote,
              controller: _note,
              label: r.note,
              helper: r.note_help,
              maxLength: reasonMaxLength,
              minLines: 2,
              maxLines: 4,
              enabled: !_busy,
            ),
            const SizedBox(height: 16),
            if (error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: InlineError(message: adminErrorText(error), qaKey: AdminKeys.reportError),
              ),
            SbButton(
              qaKey: AdminKeys.reportDismiss(type, id),
              label: r.dismiss,
              kind: SbButtonKind.tonal,
              expanded: true,
              onPressed: _busy ? null : () => _decide('dismiss'),
            ),
            const SizedBox(height: 8),
            SbButton(
              qaKey: AdminKeys.reportTrash(type, id),
              label: r.trash,
              kind: SbButtonKind.dangerOutline,
              expanded: true,
              onPressed: _busy || !group.canTrash ? null : () => _decide('trash'),
            ),
            const SizedBox(height: 8),
            SbButton(
              qaKey: AdminKeys.reportSuspend(type, id),
              label: r.suspend,
              kind: SbButtonKind.dangerOutline,
              expanded: true,
              onPressed: _busy || !group.canSuspend ? null : () => _decide('suspend'),
            ),
            const SizedBox(height: 8),
            SbButton(
              qaKey: AdminKeys.reportTrashSuspend(type, id),
              label: r.trash_and_suspend,
              kind: SbButtonKind.danger,
              expanded: true,
              onPressed: _busy || !group.canTrash || !group.canSuspend
                  ? null
                  : () => _decide('trash_and_suspend'),
            ),
            if (!group.canTrash || !group.canSuspend)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  !group.canTrash ? r.no_trash_user : r.no_author,
                  style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _ReportLine extends StatelessWidget {
  const _ReportLine({required this.report});

  final AdminReport report;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final at = report.createdAt;
    final comment = report.comment;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${report.reporterPseudonym ?? t.admin.report.reporter_deleted} · ${reportReasonLabel(report.reason)}',
          style: sb.text.body,
        ),
        if (at != null)
          Text(
            SbFormat.dateTime(at.toLocal()),
            style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
          ),
        if (comment != null && comment.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(comment, style: sb.text.bodySmall),
          ),
      ],
    );
  }
}
