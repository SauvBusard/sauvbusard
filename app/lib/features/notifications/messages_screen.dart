import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'notifications_keys.dart';
import 'notifications_models.dart';
import 'notifications_repository.dart';

class MessagesScreen extends ConsumerStatefulWidget {
  const MessagesScreen({super.key});

  @override
  ConsumerState<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends ConsumerState<MessagesScreen> {
  List<MemberNotification>? _items;
  Object? _error;
  bool _loading = true;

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
      final items = await ref.read(notificationsRepositoryProvider).mine();
      if (!mounted) return;
      setState(() {
        _items = items;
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

  @override
  Widget build(BuildContext context) {
    final m = t.notifications.messages;
    final sb = context.sb;
    final items = _items;
    final error = _error;
    final Widget body;
    if (_loading) {
      body = const SbSkeleton(kind: SbSkeletonKind.list, count: 3);
    } else if (error != null) {
      body = error is ApiException && error.isNetwork
          ? SizedBox(
              height: 360,
              child: SbEmptyState(
                illustration: SbIllustrationKind.offline,
                title: m.offline,
                message: m.offline_hint,
                actionLabel: t.common.retry,
                onAction: _load,
              ),
            )
          : SbErrorState(title: m.error, retryLabel: t.common.retry, onRetry: _load);
    } else if (items == null || items.isEmpty) {
      body = SizedBox(
        height: 360,
        child: SbEmptyState(
          qaKey: NotificationsKeys.messagesEmpty,
          icon: Icons.inbox_outlined,
          title: m.empty,
          message: m.empty_hint,
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text(m.intro, style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted)),
          ),
          SettingsGroup(
            children: [
              for (final item in items)
                SbListRow(
                  qaKey: NotificationsKeys.messageRow(item.id),
                  entity: true,
                  title: item.title,
                  subtitle: '${SbFormat.dateTime(item.createdAt.toLocal())} · ${item.body}',
                  chevron: true,
                  onTap: () => context.push('/settings/messages/${item.id}'),
                ),
            ],
          ),
        ],
      );
    }
    return QaId(
      NotificationsKeys.messagesScreen,
      child: SettingsPage(title: m.title, child: body),
    );
  }
}
