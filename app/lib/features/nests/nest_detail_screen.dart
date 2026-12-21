import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/reference/reference_repository.dart';
import '../../i18n/strings.g.dart';
import 'form_widgets.dart';
import 'nest_record.dart';
import 'nest_rules.dart';
import 'nests_keys.dart';
import 'nests_providers.dart';

class NestDetailScreen extends ConsumerWidget {
  const NestDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(nestDetailProvider(id));
    return Scaffold(
      appBar: AppBar(title: Text(t.nests.detail_title)),
      body: detail.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: QaId(
            NestsKeys.detailUnavailable,
            child: Text(t.nests.detail.unavailable),
          ),
        ),
        data: (data) => data == null
            ? Center(
                child: QaId(
                  NestsKeys.detailUnavailable,
                  child: Text(t.nests.detail.unavailable),
                ),
              )
            : _NestBody(data: data),
      ),
    );
  }
}

class _NestBody extends ConsumerWidget {
  const _NestBody({required this.data});

  final NestDetailData data;

  Future<void> _transition(
    BuildContext context,
    WidgetRef ref,
    String target,
  ) async {
    final failure = target == 'failed' || target == 'failed_protected';
    var note = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          t.nests.detail.transition_confirm_title(
            status: nestStatusLabel(target),
          ),
        ),
        content: failure
            ? QaId(
                NestsKeys.transitionNote,
                child: TextField(
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: t.nests.detail.transition_note_failure,
                  ),
                  onChanged: (v) => note = v,
                ),
              )
            : null,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(t.common.cancel),
          ),
          QaId(
            NestsKeys.transitionConfirm,
            child: FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(t.nests.detail.confirm),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(nestActionsProvider).transition(
          data,
          target,
          note: failure ? note : null,
        );
  }

  Future<bool> _confirmDelete(
    BuildContext context, {
    required String title,
    String? body,
    required String confirmKey,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: body == null ? null : Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(t.common.cancel),
          ),
          QaId(
            confirmKey,
            child: FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(t.common.delete),
            ),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _openForm(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async {
    await ref.read(nestActionsProvider).ensureLocal(data);
    if (context.mounted) await context.push(path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(currentUserProvider);
    final nest = data.nest;
    final theme = Theme.of(context);
    final editable = canEditNest(me, nest);
    final transitions = allowedTransitions(me, nest);
    final nationalCode = nest.str('national_code');
    final d = t.nests.detail;
    final base = '/nests/${nest.id}';
    final contact = nest.str('farmer_contact');
    final infoRows = <(String, String?)>[
      (t.nests.fields.season_year, '${nest.seasonYear}'),
      (t.nests.fields.sheet_type, sheetTypeLabel(nest.str('sheet_type') ?? 'NID')),
      (t.nests.fields.nest_type, nestTypeLabel(nest.str('nest_type') ?? 'birth')),
      (t.nests.fields.local_code, nest.str('local_code')),
      (t.nests.fields.commune_insee, nest.str('commune_insee')),
      (t.nests.fields.lieu_dit, nest.str('lieu_dit')),
      (
        t.nests.fields.habitat,
        nest.str('habitat') == null ? null : habitatLabel(nest.str('habitat')!),
      ),
      (t.nests.fields.pair_found_on, _date(nest.str('pair_found_on'))),
      (t.nests.fields.nest_found_on, _date(nest.str('nest_found_on'))),
      (t.nests.fields.first_visit_on, _date(nest.str('first_visit_on'))),
      (t.nests.fields.laying_estimated_on, _date(nest.str('laying_estimated_on'))),
      (t.nests.fields.fledging_on, _date(nest.str('fledging_on'))),
      (
        t.nests.fields.harvest_on,
        nest.str('harvest_on') == null
            ? null
            : '${_date(nest.str('harvest_on'))} (${datePrecisionLabel(nest.str('harvest_precision') ?? 'exact')})',
      ),
      (t.nests.fields.brood_stage, nest.str('brood_stage_first_visit')),
      (
        t.nests.fields.drone_used,
        nest.flag('drone_used')
            ? '${nest.integer('drone_flights') ?? 0}'
            : null,
      ),
      (t.nests.fields.eggs_count, nest.integer('eggs_count')?.toString()),
      (t.nests.fields.chicks_max, nest.integer('chicks_max')?.toString()),
      (
        t.nests.fields.fledged_total_label,
        nest.integer('fledged_total')?.toString(),
      ),
      (t.nests.fields.failure_cause, nest.str('failure_cause')),
      (
        t.nests.fields.protection_method,
        protectionMethodLabel(nest.str('protection_method') ?? 'NON'),
      ),
      (
        t.nests.fields.moves,
        nest.moves.isEmpty ? null : '${nest.integer('protection_moves_total_m') ?? 0} m',
      ),
      (
        t.nests.fields.male,
        _adult(nest, 'male'),
      ),
      (
        t.nests.fields.female,
        _adult(nest, 'female'),
      ),
      (
        t.nests.fields.farmer_agreement,
        farmerAgreementLabel(nest.str('farmer_agreement') ?? 'pending'),
      ),
      (t.nests.fields.remarks, nest.str('remarks')),
    ];

    return QaId(
      NestsKeys.detailScreen,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: codes.speciesColors[nest.species],
                child: const Icon(Icons.egg, color: Colors.white),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  speciesLabel(nest.species),
                  style: theme.textTheme.titleLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          QaId(
            NestsKeys.detailStatus,
            child: Text(
              nestStatusLabel(nest.status),
              style: theme.textTheme.headlineSmall,
            ),
          ),
          QaId(
            NestsKeys.detailNextAction,
            child: Text(
              d.next_action(action: nextActionLabel(nest.status)),
              style: theme.textTheme.titleMedium,
            ),
          ),
          if (nationalCode != null || !nest.blurred)
            QaId(
              NestsKeys.detailNationalCode,
              child: Text(
                nationalCode == null
                    ? d.national_code_pending
                    : d.national_code(code: nationalCode),
              ),
            ),
          const SizedBox(height: 8),
          QaId(
            NestsKeys.detailPrecision,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Chip(
                avatar: Icon(
                  nest.blurred ? Icons.blur_on : Icons.place,
                  size: 18,
                ),
                label: Text(
                  nest.blurred
                      ? d.precision_blurred(
                          km: ((ref.watch(referenceProvider).value?.blurGridM ?? 5000) / 1000)
                              .toStringAsFixed(0),
                        )
                      : d.precision_exact,
                ),
              ),
            ),
          ),
          if (nest.blurred) Text(d.blurred_hint),
          if (contact != null)
            QaId(
              NestsKeys.detailFarmerContact,
              child: Text(d.farmer_contact(contact: contact)),
            ),
          if (transitions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(d.transitions, style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in transitions)
                  QaId(
                    NestsKeys.transition(s),
                    child: OutlinedButton(
                      onPressed: () => _transition(context, ref, s),
                      child: Text(nestStatusLabel(s)),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Text(d.info, style: theme.textTheme.titleMedium),
          const Divider(),
          for (final row in infoRows)
            if (row.$2 != null && row.$2!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 4, child: Text(row.$1)),
                    Expanded(
                      flex: 5,
                      child: Text(
                        row.$2!,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 16),
          Text(d.visits, style: theme.textTheme.titleMedium),
          const Divider(),
          if (data.visits.isEmpty) Text(d.no_visits),
          for (var i = 0; i < data.visits.length; i++)
            QaId(
              NestsKeys.visit(i),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  d.visit_line(
                    date: displayDateTime.format(data.visits[i].visitedAt.toLocal()),
                    eggs: '${data.visits[i].eggsSeen ?? '—'}',
                    chicks: '${data.visits[i].chicksSeen ?? '—'}',
                  ),
                ),
                subtitle: data.visits[i].notes == null ||
                        data.visits[i].notes!.isEmpty
                    ? null
                    : Text(data.visits[i].notes!),
                onTap: editable
                    ? () => _openForm(
                          context,
                          ref,
                          '$base/visits/${data.visits[i].id}/edit',
                        )
                    : null,
                trailing: editable
                    ? QaId(
                        NestsKeys.visitDelete(i),
                        child: IconButton(
                          tooltip: d.delete_visit,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final ok = await _confirmDelete(
                              context,
                              title: d.delete_item_title,
                              confirmKey: NestsKeys.itemDeleteConfirm,
                            );
                            if (ok) {
                              await ref
                                  .read(nestActionsProvider)
                                  .deleteVisit(data.visits[i].id);
                            }
                          },
                        ),
                      )
                    : null,
              ),
            ),
          if (editable)
            QaId(
              NestsKeys.visitAdd,
              child: OutlinedButton.icon(
                onPressed: () => _openForm(context, ref, '$base/visits/new'),
                icon: const Icon(Icons.add),
                label: Text(d.add_visit),
              ),
            ),
          const SizedBox(height: 16),
          Text(d.chicks, style: theme.textTheme.titleMedium),
          const Divider(),
          if (data.chicks.isEmpty) Text(d.no_chicks),
          for (var i = 0; i < data.chicks.length; i++)
            QaId(
              NestsKeys.chick(i),
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  d.chick_line(
                    ring: data.chicks[i].ringNumber ?? '—',
                    weight: data.chicks[i].weightG == null
                        ? '—'
                        : '${data.chicks[i].weightG} g',
                    sex: chickSexLabel(data.chicks[i].sex),
                  ),
                ),
                subtitle: data.chicks[i].ageDays == null
                    ? null
                    : Text(
                        d.chick_age(
                          days: '${data.chicks[i].ageDays}',
                          date: formatIsoDate(data.chicks[i].birthOn),
                        ),
                      ),
                onTap: editable
                    ? () => _openForm(
                          context,
                          ref,
                          '$base/chicks/${data.chicks[i].id}/edit',
                        )
                    : null,
                trailing: editable
                    ? QaId(
                        NestsKeys.chickDelete(i),
                        child: IconButton(
                          tooltip: d.delete_chick,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final ok = await _confirmDelete(
                              context,
                              title: d.delete_item_title,
                              confirmKey: NestsKeys.itemDeleteConfirm,
                            );
                            if (ok) {
                              await ref
                                  .read(nestActionsProvider)
                                  .deleteChick(data.chicks[i].id);
                            }
                          },
                        ),
                      )
                    : null,
              ),
            ),
          if (editable)
            QaId(
              NestsKeys.chickAdd,
              child: OutlinedButton.icon(
                onPressed: () => _openForm(context, ref, '$base/chicks/new'),
                icon: const Icon(Icons.add),
                label: Text(d.add_chick),
              ),
            ),
          const SizedBox(height: 16),
          QaId(
            NestsKeys.history,
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(d.history, style: theme.textTheme.titleMedium),
              children: [
                for (var i = 0; i < data.history.length; i++)
                  QaId(
                    NestsKeys.historyEvent(i),
                    child: ListTile(
                      dense: true,
                      title: Text(_event(data.history[i])),
                      subtitle: _eventSubtitle(data.history[i]),
                    ),
                  ),
              ],
            ),
          ),
          if (editable) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                QaId(
                  NestsKeys.detailEdit,
                  child: FilledButton.icon(
                    onPressed: () => _openForm(context, ref, '$base/edit'),
                    icon: const Icon(Icons.edit),
                    label: Text(d.edit),
                  ),
                ),
                QaId(
                  NestsKeys.detailDelete,
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      final ok = await _confirmDelete(
                        context,
                        title: d.delete_title,
                        body: d.delete_body,
                        confirmKey: NestsKeys.detailDeleteConfirm,
                      );
                      if (!ok) return;
                      await ref.read(nestActionsProvider).deleteNest(nest.id);
                      if (context.mounted) context.go('/nests');
                    },
                    icon: const Icon(Icons.delete_outline),
                    label: Text(d.delete),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  String? _date(String? iso) => iso == null ? null : formatIsoDate(iso);

  String? _adult(NestRecord nest, String who) {
    final identity = nest.str('${who}_identity');
    if (identity == null || identity == 'unknown') return null;
    final parts = [
      adultIdentityLabel(identity),
      ?nest.str('${who}_tag_code'),
      ?nest.str('${who}_ring'),
    ];
    return parts.join(' · ');
  }

  String _event(StatusEvent e) {
    final date = displayDateTime.format(e.changedAt.toLocal());
    final to = nestStatusLabel(e.to);
    final from = e.from;
    return from == null
        ? t.nests.detail.history_created(date: date, to: to)
        : t.nests.detail.history_event(
            date: date,
            from: nestStatusLabel(from),
            to: to,
          );
  }

  Widget? _eventSubtitle(StatusEvent e) {
    final parts = [
      ?e.actorPseudonym,
      if (e.note != null && e.note!.isNotEmpty) e.note!,
    ];
    return parts.isEmpty ? null : Text(parts.join(' · '));
  }
}
