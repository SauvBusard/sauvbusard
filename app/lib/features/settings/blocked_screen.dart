import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/models.dart';
import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../community/moderation.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

final blockedUsersProvider = FutureProvider.autoDispose<List<BlockedUser>>(
  (ref) => ref.read(apiClientProvider).blocks(),
  retry: (_, _) => null,
);

class BlockedScreen extends ConsumerStatefulWidget {
  const BlockedScreen({super.key});

  @override
  ConsumerState<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends ConsumerState<BlockedScreen> {
  final Set<String> _busy = {};

  Future<void> _unblock(BlockedUser user) async {
    if (_busy.contains(user.userId)) return;
    setState(() => _busy.add(user.userId));
    final name = user.pseudonym ?? t.settings.blocked.unknown;
    try {
      await ref.read(apiClientProvider).unblock(user.userId);
      ref.invalidate(blockedUsersProvider);
      await ref.read(blocksProvider.notifier).refresh();
      if (mounted) {
        SbToast.show(context, message: t.settings.blocked.unblocked(name: name));
      }
    } on ApiException catch (e) {
      if (mounted) {
        SbToast.show(
          context,
          message: e.isNetwork ? t.common.error_network : t.common.error_generic,
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(user.userId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(blockedUsersProvider);
    return QaId(
      SettingsKeys.blockedScreen,
      child: SettingsPage(
        title: t.settings.blocked.title,
        child: BlockedBody(
          users: users,
          busy: _busy,
          onUnblock: _unblock,
          onRetry: () => ref.invalidate(blockedUsersProvider),
        ),
      ),
    );
  }
}

class BlockedBody extends StatelessWidget {
  const BlockedBody({
    super.key,
    required this.users,
    required this.onUnblock,
    required this.onRetry,
    this.busy = const {},
    this.skeletonDelay = const Duration(milliseconds: 300),
  });

  final AsyncValue<List<BlockedUser>> users;
  final ValueChanged<BlockedUser> onUnblock;
  final VoidCallback onRetry;
  final Set<String> busy;
  final Duration skeletonDelay;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final b = t.settings.blocked;
    return users.when(
      loading: () => SbSkeleton(
        kind: SbSkeletonKind.list,
        count: 3,
        appearAfter: skeletonDelay,
      ),
      error: (error, _) {
        final offline = error is ApiException && error.isNetwork;
        return offline
            ? SizedBox(
                height: 360,
                child: SbEmptyState(
                  qaKey: SettingsKeys.blockedOffline,
                  illustration: SbIllustrationKind.offline,
                  title: b.offline,
                  message: b.offline_hint,
                ),
              )
            : SbErrorState(
                qaKey: SettingsKeys.blockedError,
                title: b.error,
                retryLabel: t.common.retry,
                onRetry: onRetry,
              );
      },
      data: (list) {
        if (list.isEmpty) {
          return SizedBox(
            height: 360,
            child: SbEmptyState(
              qaKey: SettingsKeys.blockedEmpty,
              icon: Icons.visibility_off_outlined,
              title: b.empty,
              message: b.empty_hint,
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                b.intro,
                style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
              ),
            ),
            SettingsGroup(
              children: [
                for (final user in list)
                  _BlockedRow(
                    user: user,
                    busy: busy.contains(user.userId),
                    onUnblock: () => onUnblock(user),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _BlockedRow extends StatelessWidget {
  const _BlockedRow({required this.user, required this.busy, required this.onUnblock});

  final BlockedUser user;
  final bool busy;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final name = user.pseudonym ?? t.settings.blocked.unknown;
    final stacked = sbTextScale(context) > 1.3;
    final identity = Row(
      children: [
        SbAvatar(name: user.pseudonym, size: 40, deleted: user.pseudonym == null),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            name,
            style: sb.text.label.copyWith(
              fontStyle: user.pseudonym == null ? FontStyle.italic : null,
            ),
          ),
        ),
      ],
    );
    final button = SbButton(
      qaKey: SettingsKeys.blockedUnblock(user.userId),
      label: t.settings.blocked.unblock,
      kind: SbButtonKind.outline,
      loading: busy,
      onPressed: onUnblock,
    );
    return QaId(
      SettingsKeys.blockedItem(user.userId),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: sb.margin, vertical: 8),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [identity, const SizedBox(height: 8), button],
              )
            : Row(
                children: [
                  Expanded(child: identity),
                  const SizedBox(width: 8),
                  button,
                ],
              ),
      ),
    );
  }
}
