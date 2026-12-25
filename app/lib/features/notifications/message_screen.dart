import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../settings/settings_page.dart';
import 'notifications_keys.dart';
import 'notifications_models.dart';
import 'notifications_repository.dart';

class MessageScreen extends ConsumerStatefulWidget {
  const MessageScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<MessageScreen> createState() => _MessageScreenState();
}

class _MessageScreenState extends ConsumerState<MessageScreen> {
  MemberNotification? _message;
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
      final message = await ref.read(notificationsRepositoryProvider).one(widget.id);
      if (!mounted) return;
      setState(() {
        _message = message;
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
    final m = t.notifications.message;
    final sb = context.sb;
    final message = _message;
    final error = _error;
    final Widget body;
    if (_loading) {
      body = const SbSkeleton(kind: SbSkeletonKind.list, count: 2);
    } else if (error != null) {
      body = error is ApiException && error.status == 404
          ? SizedBox(
              height: 360,
              child: SbEmptyState(icon: Icons.inbox_outlined, title: m.not_found),
            )
          : SbErrorState(
              title: t.notifications.messages.error,
              retryLabel: t.common.retry,
              onRetry: _load,
            );
    } else if (message == null) {
      body = const SizedBox.shrink();
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          QaId(
            NotificationsKeys.messageTitle,
            child: Semantics(header: true, child: Text(message.title, style: sb.text.title)),
          ),
          const SizedBox(height: 4),
          Text(
            m.received_on(date: SbFormat.dateTime(message.createdAt.toLocal())),
            style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
          ),
          const SizedBox(height: 16),
          QaId(NotificationsKeys.messageBody, child: Text(message.body, style: sb.text.body)),
        ],
      );
    }
    return QaId(
      NotificationsKeys.messageScreen,
      child: SettingsPage(title: m.title, parent: '/settings/messages', child: body),
    );
  }
}
