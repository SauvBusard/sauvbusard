import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../admin/admin_common.dart';
import '../admin/admin_keys.dart';
import '../settings/settings_page.dart';
import 'notifications_keys.dart';
import 'notifications_models.dart';
import 'notifications_repository.dart';

class AdminMessagesScreen extends ConsumerStatefulWidget {
  const AdminMessagesScreen({super.key});

  @override
  ConsumerState<AdminMessagesScreen> createState() => _AdminMessagesScreenState();
}

class _AdminMessagesScreenState extends ConsumerState<AdminMessagesScreen> {
  List<AdminNotification> _items = const [];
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
      final page = await ref.read(notificationsRepositoryProvider).sent();
      if (!mounted) return;
      setState(() {
        _items = page.items;
        _cursor = page.nextCursor;
        _loading = false;
      });
    } on Object catch (e) {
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
      final page = await ref.read(notificationsRepositoryProvider).sent(cursor: cursor);
      if (!mounted) return;
      setState(() {
        _items = [..._items, ...page.items];
        _cursor = page.nextCursor;
        _loadingMore = false;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingMore = false;
        _error = e;
      });
    }
  }

  Future<void> _compose() async {
    await context.push('/admin/messages/new');
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final m = t.admin.messages;
    final sb = context.sb;
    final error = _error;
    final Widget list;
    if (_loading && _items.isEmpty) {
      list = const SbSkeleton(kind: SbSkeletonKind.list, count: 3);
    } else if (error != null && _items.isEmpty) {
      list = AdminErrorView(error: error, onRetry: _load);
    } else if (_items.isEmpty) {
      list = SizedBox(
        height: 320,
        child: SbEmptyState(
          qaKey: NotificationsKeys.adminEmpty,
          icon: Icons.campaign_outlined,
          title: m.empty,
          message: m.empty_hint,
        ),
      );
    } else {
      list = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SettingsGroup(children: [for (final item in _items) _MessageRow(item)]),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InlineError(message: adminErrorText(error), qaKey: AdminKeys.error),
            ),
          if (_cursor != null)
            SbButton(
              qaKey: NotificationsKeys.adminMore,
              label: m.more,
              kind: SbButtonKind.outline,
              loading: _loadingMore,
              onPressed: _more,
            ),
        ],
      );
    }
    return AdminPage(
      title: m.title,
      qaKey: NotificationsKeys.adminScreen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(m.intro, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
          ),
          SbButton(
            qaKey: NotificationsKeys.adminNew,
            label: m.new_message,
            expanded: true,
            leading: const Icon(Icons.edit_outlined),
            onPressed: _compose,
          ),
          const SizedBox(height: 24),
          list,
        ],
      ),
    );
  }
}

String _audienceText(AdminNotification n) => n.audience == 'all'
    ? t.admin.messages.audience_all
    : t.admin.messages.audience_grades(grades: n.grades.map(roleLabel).join(', '));

class _MessageRow extends StatelessWidget {
  const _MessageRow(this.item);

  final AdminNotification item;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final m = t.admin.messages;
    final tone = switch (item.status) {
      'sent' => SbTone.success,
      'interrupted' => SbTone.danger,
      _ => SbTone.warning,
    };
    final author = item.authorPseudonym ?? m.author_deleted;
    return QaId(
      NotificationsKeys.adminRow(item.id),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(item.title, style: sb.text.label),
            const SizedBox(height: 2),
            Text(item.body, style: sb.text.body, maxLines: 3, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Text(
              '${SbFormat.dateTime(item.createdAt.toLocal())} · ${m.author(author: author)} · ${_audienceText(item)}',
              style: sb.text.caption.copyWith(color: c.inkMuted),
            ),
            const SizedBox(height: 4),
            QaId(
              NotificationsKeys.adminRowCounts(item.id),
              child: Text(
                m.counts(
                  accounts: item.targetedAccounts,
                  targeted: item.devicesTargeted,
                  delivered: item.devicesDelivered,
                  failed: item.devicesFailed,
                ),
                style: sb.text.caption.copyWith(color: c.inkMuted),
              ),
            ),
            const SizedBox(height: 8),
            SbStatusPill(tone: tone, label: m.status[item.status] ?? item.status),
          ],
        ),
      ),
    );
  }
}
