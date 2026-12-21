import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart';
import '../../core/reference/labels.dart';
import '../../core/reference/reference_repository.dart';
import '../../i18n/strings.g.dart';
import 'observation_detail_controller.dart';
import 'observation_view.dart';
import 'observations_keys.dart';
import 'photo_image.dart';

final _format = DateFormat('dd/MM/yyyy HH:mm');

class ObservationDetailScreen extends ConsumerWidget {
  const ObservationDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(observationDetailProvider(id));
    final view = state.view;
    return QaId(
      ObservationsKeys.detailScreen,
      child: Scaffold(
        appBar: AppBar(title: Text(t.observations.detail_title)),
        body: view == null
            ? Center(
                child: state.loading
                    ? const CircularProgressIndicator()
                    : Text(t.observations.not_found),
              )
            : _DetailBody(view: view, state: state),
      ),
    );
  }
}

class _DetailBody extends ConsumerWidget {
  const _DetailBody({required this.view, required this.state});

  final ObservationView view;
  final ObservationDetailState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final me = ref.watch(currentUserProvider);
    final own = view.isOwnedBy(me?.id);
    final reference = ref.watch(referenceProvider).value;
    final blurKm = ((reference?.blurGridM ?? 5000) / 1000).round();
    final precision = view.exact
        ? (view.gpsAccuracyM != null && view.locationSource != 'map'
              ? t.observations.precision_exact_accuracy(
                  meters: view.gpsAccuracyM!.round(),
                )
              : t.observations.precision_exact)
        : t.observations.precision_blurred(km: blurKm);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            CircleAvatar(
              radius: 8,
              backgroundColor: speciesColors[view.species],
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                speciesLabel(view.species),
                style: theme.textTheme.headlineSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        QaId(
          ObservationsKeys.detailPrecision,
          child: Chip(
            avatar: Icon(view.exact ? Icons.my_location : Icons.blur_on),
            label: Text(precision),
          ),
        ),
        if (view.syncError != null)
          QaId(
            ObservationsKeys.detailSyncError,
            child: Card(
              color: theme.colorScheme.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.error_outline),
                title: Text(
                  t.observations.sync_error(message: view.syncError!),
                ),
              ),
            ),
          ),
        if (state.duplicateIds.isNotEmpty)
          QaId(
            ObservationsKeys.detailDuplicateHint,
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.content_copy),
                title: Text(
                  t.observations.duplicate_hint(
                    count: state.duplicateIds.length,
                  ),
                ),
              ),
            ),
          ),
        if (view.photos.isNotEmpty) ...[
          const SizedBox(height: 8),
          SizedBox(
            height: 140,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: view.photos.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, i) => QaId(
                ObservationsKeys.detailPhoto(i),
                child: ObservationPhoto(
                  photo: view.photos[i],
                  height: 140,
                  index: i,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 8),
        _Field(
          t.observations.fields.date,
          _format.format(view.observedAt.toLocal()),
        ),
        _Field(t.observations.fields.sex, sexLabel(view.sex)),
        _Field(
          t.observations.fields.behaviour,
          breedingOptionLabel(view.breedingIndex),
        ),
        _Field(
          t.observations.fields.tag_status,
          tagStatusLabel(view.tagStatus),
        ),
        if (view.wingTagCode != null && view.wingTagCode!.isNotEmpty)
          _Field(t.observations.fields.wing_tag, view.wingTagCode!),
        if (view.ringNumber != null && view.ringNumber!.isNotEmpty)
          _Field(t.observations.fields.ring, view.ringNumber!),
        if (view.melanistic)
          _Field(t.observations.fields.melanistic, t.observations.fields.yes),
        _Field(t.observations.fields.count, '${view.count}'),
        _Field(
          t.observations.fields.location,
          '${view.lat.toStringAsFixed(5)}, ${view.lon.toStringAsFixed(5)}',
        ),
        QaId(
          ObservationsKeys.detailLocationSource,
          child: _Field(
            t.observations.fields.location_source,
            view.locationSource == 'map'
                ? t.observations.source_map
                : t.observations.source_gps,
          ),
        ),
        if (view.notes.isNotEmpty)
          QaId(
            ObservationsKeys.detailNotes,
            child: _Field(t.observations.fields.notes, view.notes),
          ),
        QaId(ObservationsKeys.detailAuthor, child: _AuthorField(view: view)),
        const SizedBox(height: 16),
        if (view.exact)
          QaId(
            ObservationsKeys.detailJoin,
            child: FilledButton.icon(
              onPressed: () => context.push('/join/${view.id}'),
              icon: const Icon(Icons.directions),
              label: Text(t.observations.join_title),
            ),
          ),
        if (!own) _VoteSection(view: view, state: state),
        if (own && view.local) ...[
          const SizedBox(height: 8),
          QaId(
            ObservationsKeys.detailEdit,
            child: OutlinedButton.icon(
              onPressed: () => context.push('/observations/${view.id}/edit'),
              icon: const Icon(Icons.edit),
              label: Text(t.common.edit),
            ),
          ),
          const SizedBox(height: 8),
          QaId(
            ObservationsKeys.detailDelete,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: theme.colorScheme.error,
              ),
              onPressed: () => _confirmDelete(context, ref),
              icon: const Icon(Icons.delete_outline),
              label: Text(t.common.delete),
            ),
          ),
        ],
        const SizedBox(height: 96),
      ],
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.observations.delete.title),
        content: Text(t.observations.delete.body),
        actions: [
          QaId(
            ObservationsKeys.detailDeleteCancel,
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(t.common.cancel),
            ),
          ),
          QaId(
            ObservationsKeys.detailDeleteConfirm,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(t.common.delete),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(observationDetailProvider(view.id).notifier)
        .deleteObservation();
    if (!context.mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/mine');
    }
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label, style: theme.textTheme.labelLarge),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _AuthorField extends StatelessWidget {
  const _AuthorField({required this.view});

  final ObservationView view;

  @override
  Widget build(BuildContext context) {
    final label = t.observations.fields.author;
    final pseudonym = view.authorPseudonym;
    if (view.authorId == null || pseudonym == null) {
      return _Field(label, t.observations.author_deleted);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 140,
            child: Text(label, style: Theme.of(context).textTheme.labelLarge),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                onPressed: () => context.push('/users/${view.authorId}'),
                child: Text(pseudonym),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VoteSection extends ConsumerWidget {
  const _VoteSection({required this.view, required this.state});

  final ObservationView view;
  final ObservationDetailState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final controller = ref.read(observationDetailProvider(view.id).notifier);
    final up = view.myVote == 1;
    final down = view.myVote == -1;
    final failure = state.voteFailure;
    final failureText = switch (failure) {
      VoteFailure.offline => t.observations.vote.offline,
      VoteFailure.own => t.observations.vote.own,
      VoteFailure.limit => t.observations.vote.limit,
      VoteFailure.generic => t.observations.vote.generic,
      null => null,
    };
    Widget button(
      String key,
      bool active,
      IconData icon,
      String label,
      int value,
    ) {
      final onPressed = state.voting ? null : () => controller.vote(value);
      return Expanded(
        child: QaId(
          key,
          child: Semantics(
            selected: active,
            child: active
                ? FilledButton.icon(
                    onPressed: onPressed,
                    icon: Icon(icon),
                    label: Text(label),
                  )
                : OutlinedButton.icon(
                    onPressed: onPressed,
                    icon: Icon(icon),
                    label: Text(label),
                  ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 32),
        Text(t.observations.vote_title, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        Row(
          children: [
            button(
              ObservationsKeys.detailVoteUp,
              up,
              Icons.thumb_up_outlined,
              t.observations.vote_up(count: view.votesUp),
              1,
            ),
            const SizedBox(width: 8),
            button(
              ObservationsKeys.detailVoteDown,
              down,
              Icons.thumb_down_outlined,
              t.observations.vote_down(count: view.votesDown),
              -1,
            ),
          ],
        ),
        const SizedBox(height: 8),
        QaId(
          ObservationsKeys.detailScore,
          child: Text(
            t.observations.score(
              value: view.score.toStringAsFixed(2).replaceAll('.', ','),
            ),
            style: theme.textTheme.bodyMedium,
          ),
        ),
        if (view.myVote != null && !state.voteCounted)
          QaId(
            ObservationsKeys.voteNotCountedHint,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                t.observations.vote.not_counted_hint,
                style: TextStyle(color: theme.colorScheme.tertiary),
              ),
            ),
          ),
        if (failureText != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              failureText,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
      ],
    );
  }
}
