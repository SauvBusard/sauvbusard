import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/sync_status_chip.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'history_keys.dart';
import 'history_models.dart';

typedef HistoryTarget = ({HistoryEntity entity, String id});

final historyProvider = FutureProvider.autoDispose
    .family<VersionList, HistoryTarget>(
      (ref, target) => ref
          .read(apiClientProvider)
          .get(
            '/${target.entity.collection}/${target.id}/versions',
            VersionList.fromJson,
          ),
      retry: (_, _) => null,
    );

bool canOpenHistory(Me? me, String? authorId) =>
    me != null && (me.isDataManager || me.isSectorResponsible || (authorId != null && authorId == me.id));

String historyViaLabel(String via) {
  final v = t.history.via;
  return switch (via) {
    'app' => v.app,
    'web' => v.web,
    'token' => v.token,
    'admin' => v.admin,
    _ => v.system,
  };
}

class HistoryOpenRow extends StatelessWidget {
  const HistoryOpenRow({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return SbCard(
      padding: EdgeInsets.zero,
      child: SbListRow(
        qaKey: HistoryKeys.open,
        title: t.history.open,
        subtitle: t.history.open_hint,
        leading: const Icon(Icons.history_rounded),
        chevron: true,
        onTap: () => context.push(path),
      ),
    );
  }
}

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key, required this.entity, required this.id});

  final HistoryEntity entity;
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final target = (entity: entity, id: id);
    final history = ref.watch(historyProvider(target));
    return QaId(
      HistoryKeys.screen,
      child: Scaffold(
        backgroundColor: context.sb.colors.background,
        body: Column(
          children: [
            SbAppBar(
              title: t.history.title,
              leading: SbLeading.back,
              leadingLabel: t.common.back,
              onLeading: () => context.canPop() ? context.pop() : context.go('/'),
              actions: const [SyncStatusChip(), SizedBox(width: 8)],
            ),
            Expanded(
              child: HistoryBody(
                history: history,
                onRetry: () => ref.invalidate(historyProvider(target)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HistoryBody extends StatelessWidget {
  const HistoryBody({super.key, required this.history, required this.onRetry});

  final AsyncValue<VersionList> history;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final s = t.history;
    return history.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(16),
        child: SbSkeleton(kind: SbSkeletonKind.list, count: 4),
      ),
      error: (error, _) {
        if (error is ApiException && error.isNetwork) {
          return SbEmptyState(
            qaKey: HistoryKeys.offline,
            illustration: SbIllustrationKind.offline,
            title: s.offline,
            message: s.offline_hint,
            actionLabel: t.common.retry,
            actionQaKey: HistoryKeys.retry,
            onAction: onRetry,
          );
        }
        if (error is ApiException && error.status == 403) {
          return SbEmptyState(
            qaKey: HistoryKeys.forbidden,
            icon: Icons.lock_outline_rounded,
            title: s.forbidden,
          );
        }
        return Padding(
          padding: const EdgeInsets.all(16),
          child: SbErrorState(
            qaKey: HistoryKeys.error,
            retryQaKey: HistoryKeys.retry,
            title: s.error,
            retryLabel: t.common.retry,
            onRetry: onRetry,
          ),
        );
      },
      data: (list) {
        if (list.items.isEmpty) {
          return SbEmptyState(
            qaKey: HistoryKeys.empty,
            icon: Icons.history_rounded,
            title: s.empty,
          );
        }
        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: SbSizing.maxContentWidth),
            child: ListView(
              padding: EdgeInsets.fromLTRB(sb.margin, 12, sb.margin, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    s.intro,
                    style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                  ),
                ),
                for (final v in list.items) ...[
                  _VersionCard(version: v),
                  const SizedBox(height: 12),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _VersionCard extends StatelessWidget {
  const _VersionCard({required this.version});

  final ContentVersion version;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final s = t.history;
    final byLine = s.by_line(
      actor: version.actorPseudonym ?? s.unknown_actor,
      via: historyViaLabel(version.via),
      date: SbFormat.dateTime(version.createdAt.toLocal()),
    );
    final reason = version.reason;
    return SbCard(
      qaKey: HistoryKeys.item(version.version),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(version.label, style: sb.text.label),
          if (version.summary.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(version.summary, style: sb.text.body),
          ],
          if (reason != null && reason.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(s.reason(reason: reason), style: sb.text.bodySmall),
          ],
          const SizedBox(height: 6),
          Text(
            byLine,
            style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
          ),
        ],
      ),
    );
  }
}
