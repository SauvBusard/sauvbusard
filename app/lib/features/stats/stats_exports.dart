import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/share_feedback.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../nests/national_export.dart';
import 'stats_keys.dart';
import 'stats_models.dart';
import 'stats_repository.dart';

class StatsExports extends ConsumerStatefulWidget {
  const StatsExports({super.key, required this.filters});

  final StatsFilters filters;

  @override
  ConsumerState<StatsExports> createState() => _StatsExportsState();
}

class _StatsExportsState extends ConsumerState<StatsExports> {
  String? _busy;

  Future<void> _export(String path, String filename, {required bool dated}) async {
    if (_busy != null) return;
    setState(() => _busy = filename);
    try {
      final csv = await ref.read(apiClientProvider).get(
            path,
            (d) => d is String ? d : utf8.decode(d as List<int>),
            query: exportQuery(widget.filters, dated: dated),
          );
      if (!mounted) return;
      await shareFile(
        context,
        ref,
        filename: filename,
        bytes: Uint8List.fromList(utf8.encode(csv)),
        mimeType: 'text/csv',
      );
    } on ApiException catch (e) {
      if (isMembershipDenial(e)) {
        await ref.read(sessionProvider.notifier).membershipDenied();
      }
      if (!mounted) return;
      SbToast.show(
        context,
        message: isMembershipDenial(e)
            ? t.auth.members_only.short
            : t.stats.exports.error,
      );
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final e = t.stats.exports;
    final allowed = ref.watch(currentUserProvider)?.isDataManager ?? false;
    return QaId(
      StatsKeys.exportsTitle,
      child: SbCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(header: true, child: Text(e.title, style: sb.text.titleSmall)),
            const SizedBox(height: 4),
            Text(e.hint, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
            const SizedBox(height: 4),
            QaId(
              StatsKeys.exportsNotice,
              child: Text(e.notice, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
            ),
            const SizedBox(height: 12),
            if (!allowed)
              QaId(
                StatsKeys.exportsReserved,
                child: Text(e.reserved, style: sb.text.bodySmall),
              ),
            if (allowed) ...[
              SbButton(
                label: e.observations,
                kind: SbButtonKind.outline,
                expanded: true,
                leading: const Icon(Icons.file_download_outlined),
                loading: _busy == 'observations.csv',
                onPressed: _busy != null
                    ? null
                    : () => _export('/exports/observations.csv', 'observations.csv', dated: true),
                qaKey: StatsKeys.exportObservations,
              ),
              const SizedBox(height: 8),
              SbButton(
                label: e.nests,
                kind: SbButtonKind.outline,
                expanded: true,
                leading: const Icon(Icons.file_download_outlined),
                loading: _busy == 'nests.csv',
                onPressed: _busy != null
                    ? null
                    : () => _export('/exports/nests.csv', 'nests.csv', dated: false),
                qaKey: StatsKeys.exportNests,
              ),
              if (canExportNationalXlsx(ref.watch(currentUserProvider))) ...[
                const SizedBox(height: 8),
                SbButton(
                  label: e.national,
                  kind: SbButtonKind.outline,
                  expanded: true,
                  leading: const Icon(Icons.table_view_outlined),
                  onPressed: _busy != null ? null : () => showNationalExportSheet(context),
                  qaKey: StatsKeys.exportNational,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
