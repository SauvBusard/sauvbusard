import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

class MyReportsScreen extends ConsumerStatefulWidget {
  const MyReportsScreen({super.key});

  @override
  ConsumerState<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends ConsumerState<MyReportsScreen> {
  List<MyReport>? _items;
  String? _cursor;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(apiClientProvider).myReports();
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _cursor = page.nextCursor;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await ref.read(apiClientProvider).myReports(cursor: cursor);
      if (!mounted) return;
      setState(() {
        _items = [...?_items, ...page.items];
        _cursor = page.nextCursor;
        _loadingMore = false;
      });
    } on ApiException {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = t.settings.reports;
    final Widget body;
    final items = _items;
    final error = _error;
    if (_loading) {
      body = const SbSkeleton(kind: SbSkeletonKind.list, count: 3);
    } else if (error != null) {
      body = error is ApiException && error.isNetwork
          ? SizedBox(
              height: 360,
              child: SbEmptyState(
                qaKey: SettingsKeys.reportsOffline,
                illustration: SbIllustrationKind.offline,
                title: r.offline,
                message: r.offline_hint,
              ),
            )
          : SbErrorState(
              qaKey: SettingsKeys.reportsError,
              title: r.error,
              retryLabel: t.common.retry,
              onRetry: _load,
            );
    } else if (items == null || items.isEmpty) {
      body = SizedBox(
        height: 360,
        child: SbEmptyState(
          qaKey: SettingsKeys.reportsEmpty,
          icon: Icons.flag_outlined,
          title: r.empty,
          message: r.empty_hint,
        ),
      );
    } else {
      final sb = context.sb;
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(
              r.intro,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
          ),
          SettingsGroup(children: [for (final item in items) _ReportRow(item)]),
          if (_cursor != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: SbButton(
                qaKey: SettingsKeys.reportsMore,
                label: r.more,
                kind: SbButtonKind.outline,
                loading: _loadingMore,
                onPressed: _more,
              ),
            ),
        ],
      );
    }
    return QaId(
      SettingsKeys.reportsScreen,
      child: SettingsPage(title: r.title, child: body),
    );
  }
}

class _ReportRow extends StatelessWidget {
  const _ReportRow(this.report);

  final MyReport report;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final r = t.settings.reports;
    final resolved = report.resolvedAt;
    final tone = switch (report.status) {
      'actioned' => SbTone.success,
      'dismissed' => SbTone.neutral,
      _ => SbTone.warning,
    };
    return QaId(
      SettingsKeys.reportItem(report.id),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              r.target[report.targetType] ?? report.targetType,
              style: sb.text.label,
            ),
            Text(
              t.moderation.reasons[report.reason] ?? report.reason,
              style: sb.text.body,
            ),
            const SizedBox(height: 4),
            Text(
              r.sent_on(date: SbFormat.date(report.createdAt.toLocal())),
              style: sb.text.caption.copyWith(color: c.inkMuted),
            ),
            if (resolved != null)
              Text(
                r.resolved_on(date: SbFormat.date(resolved.toLocal())),
                style: sb.text.caption.copyWith(color: c.inkMuted),
              ),
            const SizedBox(height: 8),
            SbStatusPill(
              qaKey: SettingsKeys.reportStatus(report.id),
              tone: tone,
              label: r.status[report.status] ?? report.status,
            ),
          ],
        ),
      ),
    );
  }
}
