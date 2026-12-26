import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/device/providers.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'admin_common.dart';
import 'admin_keys.dart';
import 'admin_models.dart';
import 'admin_report_labels.dart';
import 'admin_report_thumb.dart';
import 'admin_repository.dart';

const _states = ['open', 'dismissed', 'actioned'];

class AdminReportsScreen extends StatelessWidget {
  const AdminReportsScreen({super.key});

  @override
  Widget build(BuildContext context) => AdminPage(
    title: t.admin.reports_screen.title,
    qaKey: AdminKeys.reportsScreen,
    child: const _ReportsBody(),
  );
}

class _ReportsBody extends ConsumerStatefulWidget {
  const _ReportsBody();

  @override
  ConsumerState<_ReportsBody> createState() => _ReportsBodyState();
}

class _ReportsBodyState extends ConsumerState<_ReportsBody> {
  String _status = 'open';
  List<AdminReportGroup> _items = const [];
  String? _cursor;
  Object? _error;
  bool _loading = true;
  bool _loadingMore = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await ref.read(adminRepositoryProvider).reports(status: _status);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = page.items;
        _cursor = page.nextCursor;
        _loading = false;
      });
    } on Object catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _more() async {
    final cursor = _cursor;
    if (cursor == null || _loadingMore) return;
    final generation = _generation;
    setState(() => _loadingMore = true);
    try {
      final page = await ref.read(adminRepositoryProvider).reports(status: _status, cursor: cursor);
      if (!mounted || generation != _generation) return;
      setState(() {
        _items = [..._items, ...page.items];
        _cursor = page.nextCursor;
        _loadingMore = false;
      });
    } on Object catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loadingMore = false;
        _error = e;
      });
    }
  }

  void _select(String status) {
    if (status == _status) return;
    setState(() {
      _status = status;
      _items = const [];
      _cursor = null;
    });
    _load();
  }

  Future<void> _open(AdminReportGroup group) async {
    final resolved = await context.push<AdminReportGroup>(
      '/admin/reports/${group.targetType}/${group.targetId}',
      extra: group,
    );
    if (!mounted) return;
    if (resolved != null) {
      SbToast.show(context, message: reportDoneMessage(resolved), qaKey: AdminKeys.reportsToast);
      await ref.read(sessionProvider.notifier).refreshMe();
    }
    if (mounted) await _load();
  }

  Widget _body() {
    final a = t.admin.reports_screen;
    final error = _error;
    if (_loading && _items.isEmpty) return const SbSkeleton(kind: SbSkeletonKind.list, count: 4);
    if (error != null && _items.isEmpty) return AdminErrorView(error: error, onRetry: _load);
    if (_items.isEmpty) {
      final open = _status == 'open';
      return SizedBox(
        height: 360,
        child: SbEmptyState(
          qaKey: AdminKeys.reportsEmpty,
          icon: Icons.flag_outlined,
          title: open ? a.empty_open : a.empty_closed,
          message: open ? a.empty_open_hint : a.empty_closed_hint,
        ),
      );
    }
    final now = ref.read(clockProvider).now();
    final compact = sbTextScale(context) >= 1.3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroup(
          children: [
            for (final group in _items)
              SbListRow(
                qaKey: AdminKeys.reportGroup(group.targetType, group.targetId),
                entity: true,
                leading: compact ? null : ReportThumb(group: group),
                title: group.targetLabel,
                subtitle: [
                  '${reportKindLabel(group.targetType)} · ${reportAuthorLine(group)}',
                  group.isOpen
                      ? '${group.count == 1 ? a.count_one : a.count_many(count: group.count)} · ${reportAgeText(group, now)}'
                      : reportRecap(group),
                  if (group.underReview && group.isOpen) a.under_review,
                ].join('\n'),
                trailing: group.isOpen || compact
                    ? null
                    : SbStatusPill(
                        qaKey: AdminKeys.reportState(group.targetType, group.targetId),
                        label: a.state[group.status] ?? group.status,
                        tone: group.status == 'actioned' ? SbTone.success : SbTone.neutral,
                      ),
                chevron: true,
                onTap: () => _open(group),
              ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: InlineError(message: adminErrorText(error), qaKey: AdminKeys.error),
          ),
        if (_cursor != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: SbButton(
              qaKey: AdminKeys.reportsMore,
              label: a.more,
              kind: SbButtonKind.outline,
              loading: _loadingMore,
              onPressed: _more,
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final a = t.admin.reports_screen;
    final sb = context.sb;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Text(a.intro, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: SbSegmented<String>(
            groupLabel: a.title,
            value: _status,
            qaKey: AdminKeys.reportsFilter,
            onChanged: _select,
            choices: [for (final s in _states) SbChoice(value: s, label: a.state[s] ?? s)],
          ),
        ),
        _body(),
      ],
    );
  }
}
