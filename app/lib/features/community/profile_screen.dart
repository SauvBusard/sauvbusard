import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/sync_status_chip.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'block_dialog.dart';
import 'community_keys.dart';
import 'moderation.dart';
import 'profile_controller.dart';
import 'public_user.dart';
import 'report_sheet.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider(userId));
    final me = ref.watch(currentUserProvider);
    final user = profile.value;
    final isSelf = me?.id == userId;
    return QaId(
      CommunityKeys.profileScreen,
      child: Scaffold(
        backgroundColor: context.sb.colors.background,
        body: Column(
          children: [
            SbAppBar(
              title: t.community.profile_title,
              leading: SbLeading.back,
              leadingLabel: t.common.back,
              onLeading: () =>
                  context.canPop() ? context.pop() : context.go('/map'),
              actions: [
                const SyncStatusChip(),
                if (user != null && !isSelf && !user.blockedByMe)
                  SbOverflowMenu(
                    semanticLabel: t.community.menu_label,
                    qaKey: CommunityKeys.profileMore,
                    entries: [
                      SbMenuEntry(
                        label: t.observations.menu.report,
                        icon: Icons.flag_outlined,
                        qaKey: CommunityKeys.profileReport,
                        onTap: () => showReportSheet(
                          context,
                          target: ReportTarget.user,
                          targetId: user.id,
                          authorId: user.id,
                          authorPseudonym: user.pseudonym,
                        ),
                      ),
                      SbMenuEntry(
                        label: t.observations.menu.block,
                        icon: Icons.visibility_off_outlined,
                        qaKey: CommunityKeys.profileBlock,
                        onTap: () async {
                          final done = await confirmAndBlock(
                            context,
                            ref,
                            userId: user.id,
                            pseudonym: user.pseudonym,
                          );
                          if (done) {
                            ref
                                .read(profileProvider(user.id).notifier)
                                .setBlocked(true);
                          }
                        },
                      ),
                    ],
                  ),
              ],
            ),
            Expanded(
              child: profile.when(
                data: (user) => user.blockedByMe
                    ? _BlockedBody(user: user)
                    : _ProfileBody(user: user, isSelf: isSelf),
                loading: () => const Padding(
                  padding: EdgeInsets.all(16),
                  child: SbSkeleton(kind: SbSkeletonKind.card, height: 220),
                ),
                error: (error, _) => _ProfileError(
                  offline: error is ApiException && error.isNetwork,
                  onRetry: () => ref.invalidate(profileProvider(userId)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileError extends StatelessWidget {
  const _ProfileError({required this.offline, required this.onRetry});

  final bool offline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (offline) {
      return SbEmptyState(
        qaKey: CommunityKeys.profileError,
        illustration: SbIllustrationKind.offline,
        title: t.community.online_only,
        message: t.community.offline_message,
        actionLabel: t.common.retry,
        onAction: onRetry,
      );
    }
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: SbErrorState(
          qaKey: CommunityKeys.profileError,
          title: t.community.not_found,
          retryLabel: t.common.retry,
          onRetry: onRetry,
        ),
      ),
    );
  }
}

class _BlockedBody extends ConsumerWidget {
  const _BlockedBody({required this.user});

  final PublicUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    return QaId(
      CommunityKeys.profileBlocked,
      child: Center(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(sb.margin + 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SbAvatar(size: 72, hidden: true),
              const SizedBox(height: 16),
              Text(
                user.pseudonym,
                style: sb.text.headline,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Semantics(
                header: true,
                child: Text(
                  t.moderation.blocked.title,
                  style: sb.text.titleSmall,
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t.moderation.blocked.message,
                style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              SbButton(
                label: t.moderation.unblock.action,
                kind: SbButtonKind.outline,
                qaKey: CommunityKeys.profileUnblock,
                onPressed: () async {
                  final outcome = await ref
                      .read(blocksProvider.notifier)
                      .unblock(user.id);
                  if (!context.mounted) return;
                  if (outcome == BlockOutcome.failed) {
                    SbToast.show(context, message: t.moderation.unblock.failed);
                    return;
                  }
                  ref.read(profileProvider(user.id).notifier).setBlocked(false);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.user, required this.isSelf});

  final PublicUser user;
  final bool isSelf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final since = user.memberSinceDate;
    final level =
        t.community.levels[user.reputationLevel] ?? user.reputationLevel;
    return ListView(
      padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
      children: [
        Row(
          children: [
            SbAvatar(name: user.pseudonym, size: 72),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.pseudonym, style: sb.text.headline),
                  if (user.displayName != null && user.displayName!.isNotEmpty)
                    Text(user.displayName!, style: sb.text.body),
                  if (since != null)
                    QaId(
                      CommunityKeys.profileMemberSince,
                      child: Text(
                        t.community.member_since(
                          month: SbFormat.monthYear(since),
                        ),
                        style: sb.text.bodySmall.copyWith(color: c.inkMuted),
                      ),
                    ),
                  if (user.role != 'observer')
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        roleLabel(user.role),
                        style: sb.text.labelSmall.copyWith(color: c.inkMuted),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        SbCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                spacing: 12,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(t.community.level, style: sb.text.label),
                      const SizedBox(width: 8),
                      SbStatusPill.level(
                        code: user.reputationLevel,
                        label: level,
                        qaKey: CommunityKeys.profileLevel,
                      ),
                    ],
                  ),
                  QaId(
                    CommunityKeys.profileReputation,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${t.community.reputation} ',
                            style: sb.text.bodySmall.copyWith(
                              color: c.inkMuted,
                            ),
                          ),
                          TextSpan(
                            text: t.community.reputation_value(
                              value: user.reputation,
                            ),
                            style: sb.text.label,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _ReputationBar(value: user.reputation),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _StatTiles(
          tiles: [
            SbStatTile(
              size: SbStatSize.compact,
              label: t.community.observations,
              value: SbFormat.integer(user.observationCount),
              qaKey: CommunityKeys.profileObservations,
            ),
            SbStatTile(
              size: SbStatSize.compact,
              label: t.community.nests,
              value: SbFormat.integer(user.nestCount),
              qaKey: CommunityKeys.profileNests,
            ),
            SbStatTile(
              size: SbStatSize.compact,
              label: t.community.endorsements_count,
              value: SbFormat.integer(user.endorsementCount),
              valueQaKey: CommunityKeys.profileEndorseCount,
            ),
          ],
        ),
        const SizedBox(height: 12),
        QaId(
          CommunityKeys.profileVotes,
          child: Text(
            t.community.votes_received(
              up: t.community.votes_up(n: user.votesUpReceived),
              down: t.community.votes_down(n: user.votesDownReceived),
            ),
            style: sb.text.bodySmall.copyWith(color: c.inkMuted),
          ),
        ),
        if (!isSelf) ...[
          const SizedBox(height: 20),
          user.endorsedByMe
              ? SbButton(
                  label: t.community.endorsed,
                  leading: const Icon(Icons.verified_rounded),
                  expanded: true,
                  qaKey: CommunityKeys.profileEndorse,
                  onPressed: () => _toggle(context, ref),
                )
              : SbButton(
                  label: t.community.endorse,
                  kind: SbButtonKind.outline,
                  leading: const Icon(Icons.verified_outlined),
                  expanded: true,
                  qaKey: CommunityKeys.profileEndorse,
                  onPressed: () => _toggle(context, ref),
                ),
        ],
      ],
    );
  }

  Future<void> _toggle(BuildContext context, WidgetRef ref) async {
    final failure = await ref
        .read(profileProvider(user.id).notifier)
        .toggleEndorse();
    if (failure == null || !context.mounted) return;
    final message = switch (failure) {
      EndorseFailure.offline => t.community.endorse_offline,
      EndorseFailure.limit => t.community.endorse_limit,
      EndorseFailure.generic => t.community.endorse_failed,
    };
    SbToast.show(context, message: message);
  }
}

class _ReputationBar extends StatelessWidget {
  const _ReputationBar({required this.value});

  final int value;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final filled = (value / 10).ceil().clamp(0, 10);
    return Semantics(
      label: t.community.reputation_value(value: value),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var i = 0; i < 10; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(
                  child: Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: i < filled ? c.primary : c.surfaceSunken,
                      borderRadius: BorderRadius.circular(3),
                      border: i < filled
                          ? null
                          : Border.all(color: c.line, width: sb.borderWidth),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, box) {
              final style = sb.text.caption.copyWith(color: c.inkMuted);
              return SizedBox(
                height: 16,
                child: Stack(
                  children: [
                    Positioned(
                      left: box.maxWidth * 0.4 - 8,
                      child: Text('40', style: style),
                    ),
                    Positioned(
                      left: box.maxWidth * 0.7 - 8,
                      child: Text('70', style: style),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _StatTiles extends StatelessWidget {
  const _StatTiles({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 19;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            tiles[i],
          ],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tiles[i]),
          ],
        ],
      ),
    );
  }
}
