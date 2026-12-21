import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../i18n/strings.g.dart';
import 'community_keys.dart';
import 'profile_controller.dart';
import 'public_user.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.userId});

  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider(userId));
    final me = ref.watch(currentUserProvider);
    return QaId(
      CommunityKeys.profileScreen,
      child: Scaffold(
        appBar: AppBar(title: Text(t.community.profile_title)),
        body: profile.when(
          data: (user) => _ProfileBody(user: user, isSelf: me?.id == user.id),
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => Center(
            child: QaId(
              CommunityKeys.profileError,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      error is ApiException && error.isNetwork
                          ? t.common.error_network
                          : t.community.not_found,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => ref.invalidate(profileProvider(userId)),
                      child: Text(t.common.retry),
                    ),
                  ],
                ),
              ),
            ),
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
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 28,
              child: Text(
                user.pseudonym.isEmpty ? '?' : user.pseudonym[0].toUpperCase(),
                style: theme.textTheme.headlineSmall,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(user.pseudonym, style: theme.textTheme.headlineSmall),
                  if (user.displayName != null && user.displayName!.isNotEmpty)
                    Text(user.displayName!),
                  if (user.role != 'observer') Text(roleLabel(user.role)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        QaId(
          CommunityKeys.profileMemberSince,
          child: _Line(t.community.member_since, user.memberSinceLabel),
        ),
        QaId(
          CommunityKeys.profileObservations,
          child: _Line(t.community.observations, '${user.observationCount}'),
        ),
        QaId(
          CommunityKeys.profileNests,
          child: _Line(t.community.nests, '${user.nestCount}'),
        ),
        QaId(
          CommunityKeys.profileReputation,
          child: _Line(
            t.community.reputation,
            t.community.reputation_value(value: user.reputation),
          ),
        ),
        QaId(
          CommunityKeys.profileLevel,
          child: _Line(
            t.community.level,
            t.community.levels[user.reputationLevel] ?? user.reputationLevel,
          ),
        ),
        _Line(
          t.community.votes_received,
          t.community.votes_received_value(
            up: user.votesUpReceived,
            down: user.votesDownReceived,
          ),
        ),
        QaId(
          CommunityKeys.profileEndorseCount,
          child: _Line(t.community.endorsements, '${user.endorsementCount}'),
        ),
        const SizedBox(height: 24),
        if (!isSelf)
          QaId(
            CommunityKeys.profileEndorse,
            child: user.endorsedByMe
                ? FilledButton.icon(
                    onPressed: () => _toggle(context, ref),
                    icon: const Icon(Icons.verified),
                    label: Text(t.community.endorsed),
                  )
                : OutlinedButton.icon(
                    onPressed: () => _toggle(context, ref),
                    icon: const Icon(Icons.verified_outlined),
                    label: Text(t.community.endorse),
                  ),
          ),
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
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.end)),
        ],
      ),
    );
  }
}
