import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/reference_repository.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'community_keys.dart';
import 'moderation.dart';

const reportCommentMax = 500;

Future<void> showReportSheet(
  BuildContext context, {
  required ReportTarget target,
  required String targetId,
  String? authorId,
  String? authorPseudonym,
}) {
  return showSbSheet<void>(
    context: context,
    title: t.moderation.report_title[target.name],
    builder: (_) => ReportSheetBody(
      target: target,
      targetId: targetId,
      authorId: authorId,
      authorPseudonym: authorPseudonym,
    ),
  );
}

class ReportSheetBody extends ConsumerStatefulWidget {
  const ReportSheetBody({
    super.key,
    required this.target,
    required this.targetId,
    this.authorId,
    this.authorPseudonym,
  });

  final ReportTarget target;
  final String targetId;
  final String? authorId;
  final String? authorPseudonym;

  @override
  ConsumerState<ReportSheetBody> createState() => _ReportSheetBodyState();
}

class _ReportSheetBodyState extends ConsumerState<ReportSheetBody> {
  final _comment = TextEditingController();
  String? _reason;
  bool _showError = false;
  bool _sending = false;
  ReportOutcome? _outcome;
  bool _blocked = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  List<String> _reasons() {
    final raw = ref.watch(referenceProvider).value?.raw['report_reasons'];
    if (raw is List && raw.isNotEmpty) {
      return [
        for (final r in raw)
          if (r is Map && r['code'] is String) r['code'] as String,
      ];
    }
    return defaultReportReasons;
  }

  String _reasonLabel(String code) {
    final local = t.moderation.reasons[code];
    if (local != null) return local;
    final raw = ref.read(referenceProvider).value?.raw['report_reasons'];
    if (raw is List) {
      for (final r in raw) {
        if (r is Map && r['code'] == code) return '${r['label_fr'] ?? code}';
      }
    }
    return code;
  }

  Future<void> _submit() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    if (reason == 'other' && _comment.text.trim().isEmpty) {
      setState(() => _showError = true);
      return;
    }
    setState(() => _sending = true);
    final outcome = await ref
        .read(blocksProvider.notifier)
        .report(
          target: widget.target,
          targetId: widget.targetId,
          reason: reason,
          comment: _comment.text,
        );
    if (!mounted) return;
    setState(() {
      _sending = false;
      _outcome = outcome;
    });
  }

  Future<void> _blockToo() async {
    final id = widget.authorId;
    if (id == null) return;
    await ref
        .read(blocksProvider.notifier)
        .block(id, widget.authorPseudonym);
    if (mounted) setState(() => _blocked = true);
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    final outcome = _outcome;
    final child = outcome == null || outcome == ReportOutcome.rateLimited ||
            outcome == ReportOutcome.own || outcome == ReportOutcome.failed
        ? _form(context, outcome)
        : _done(context, outcome);
    return Padding(padding: EdgeInsets.only(bottom: inset), child: child);
  }

  Widget _form(BuildContext context, ReportOutcome? failure) {
    final sb = context.sb;
    final c = sb.colors;
    final reasons = _reasons();
    final failureText = switch (failure) {
      ReportOutcome.rateLimited => t.moderation.limit,
      ReportOutcome.own => t.moderation.own,
      ReportOutcome.failed => t.moderation.failed,
      _ => null,
    };
    return QaId(
      CommunityKeys.reportSheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final code in reasons)
            QaId(
              CommunityKeys.reportReason(code),
              child: Semantics(
                inMutuallyExclusiveGroup: true,
                selected: _reason == code,
                child: SbListRow(
                  title: _reasonLabel(code),
                  semanticLabel: _reasonLabel(code),
                  leading: Icon(
                    _reason == code
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: _reason == code ? c.primary : c.inkMuted,
                  ),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _reason = code);
                  },
                ),
              ),
            ),
          const SizedBox(height: 12),
          SbTextField(
            controller: _comment,
            label: t.moderation.comment,
            qaKey: CommunityKeys.reportComment,
            minLines: 3,
            maxLines: 5,
            maxLength: reportCommentMax,
            onChanged: (_) {
              if (_showError) setState(() => _showError = false);
            },
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _showError
                    ? QaId(
                        CommunityKeys.reportCommentError,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 16,
                              color: c.danger,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                t.moderation.comment_error,
                                style: sb.text.caption.copyWith(
                                  color: c.danger,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _comment,
                builder: (context, value, _) => QaId(
                  CommunityKeys.reportCommentCounter,
                  child: Text(
                    t.moderation.comment_counter(
                      count: value.text.length,
                      max: reportCommentMax,
                    ),
                    style: sb.text.caption.copyWith(color: c.inkMuted),
                  ),
                ),
              ),
            ],
          ),
          if (failureText != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                failureText,
                style: sb.text.bodySmall.copyWith(color: c.danger),
              ),
            ),
          const SizedBox(height: 16),
          SbButton(
            label: _sending ? t.moderation.sending : t.moderation.submit,
            onPressed: _reason == null ? null : _submit,
            loading: _sending,
            expanded: true,
            qaKey: CommunityKeys.reportSubmit,
          ),
        ],
      ),
    );
  }

  Widget _done(BuildContext context, ReportOutcome outcome) {
    final sb = context.sb;
    final c = sb.colors;
    final canBlock = widget.authorId != null &&
        !ref.read(blocksProvider).isBlocked(widget.authorId);
    return QaId(
      CommunityKeys.reportSheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          SbCard(
            tone: outcome == ReportOutcome.queued
                ? SbTone.info
                : SbTone.success,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  outcome == ReportOutcome.queued
                      ? Icons.cloud_upload_outlined
                      : Icons.check_circle_outline_rounded,
                  color: c.ink,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: QaId(
                    CommunityKeys.reportDone,
                    child: Text(
                      outcome == ReportOutcome.queued
                          ? t.moderation.queued
                          : t.moderation.done,
                      style: sb.text.body,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_blocked)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                t.moderation.blocked_too,
                style: sb.text.bodySmall.copyWith(color: c.inkMuted),
              ),
            )
          else if (canBlock)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: SbButton(
                label: t.moderation.block_too,
                kind: SbButtonKind.outline,
                expanded: true,
                onPressed: _blockToo,
                qaKey: CommunityKeys.reportBlockToo,
              ),
            ),
          SbButton(
            label: t.moderation.close,
            kind: SbButtonKind.tonal,
            expanded: true,
            onPressed: () => Navigator.of(context).pop(),
            qaKey: CommunityKeys.reportClose,
          ),
        ],
      ),
    );
  }
}
