import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/reference/codes.dart' as codes;
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/labels.dart';
import '../../core/ui/map_tiles.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../glossary/glossary_data.dart';
import '../map/join_screen.dart' show externalNavigationUri;
import '../observations/media_sync.dart';
import '../observations/media_viewer.dart' show openVideoPlayer;
import '../observations/observation_view.dart' show VideoRef;
import 'nest_lifecycle.dart';
import 'nest_record.dart';
import 'nests_keys.dart';
import 'nests_providers.dart';
import 'places.dart';

String _date(DateTime value) => SbFormat.date(value.toLocal());

String _nbsp(String value) => value.replaceAll(' ', SbFormat.nbsp);

class NestHeader extends StatelessWidget {
  const NestHeader({
    super.key,
    required this.data,
    required this.now,
    this.pending = false,
  });

  final NestDetailData data;
  final DateTime now;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final nest = data.nest;
    final since = statusSince(data.history, nest.status);
    final days = since == null ? null : now.difference(since).inDays;
    final sinceLabel = days == null
        ? null
        : days <= 0
        ? t.nests.list.since_today
        : t.nests.list.since_days(n: days);
    final place = [
      if (nest.str('local_code') != null) nest.str('local_code')!,
      if (nest.str('lieu_dit') != null) nest.str('lieu_dit')!,
    ].join(' · ');
    final code = nest.str('national_code');
    final d = t.nests.detail;
    final author = nest.authorHidden ? d.author_hidden : nest.authorPseudonym;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SbSpeciesBadge(species: nest.species, size: 24),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${speciesLabel(nest.species)} · ${nest.seasonYear}',
                style: sb.text.caption.copyWith(color: c.inkMuted),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        QaId(
          NestsKeys.detailStatus,
          child: Semantics(
            header: true,
            child: Text(nestStatusLabel(nest.status), style: sb.text.headline),
          ),
        ),
        if (sinceLabel != null)
          Text(
            sinceLabel,
            style: sb.text.bodySmall.copyWith(color: c.inkMuted),
          ),
        const SizedBox(height: 8),
        if (place.isNotEmpty) Text(place, style: sb.text.titleSmall),
        QaId(
          NestsKeys.detailNationalCode,
          child: Text(
            code ?? d.national_code_pending,
            style: code == null
                ? sb.text.bodySmall.copyWith(color: c.inkMuted)
                : sb.text.mono,
          ),
        ),
        const SizedBox(height: 4),
        QaId(
          NestsKeys.detailPrecision,
          child: Text(
            d.precision_exact,
            style: sb.text.caption.copyWith(color: c.inkMuted),
          ),
        ),
        if (pending || nest.underReview) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (pending)
                SbStatusPill(
                  qaKey: NestsKeys.detailPending,
                  icon: Icons.cloud_upload_outlined,
                  tone: SbTone.neutral,
                  label: t.nests.pending_sync,
                ),
              if (nest.underReview)
                SbStatusPill(label: d.under_review, tone: SbTone.warning),
            ],
          ),
        ],
        if (author != null) ...[
          const SizedBox(height: 8),
          QaId(
            nest.authorHidden
                ? NestsKeys.detailAuthorHidden
                : 'nest_detail.author',
            child: Text(
              author,
              style: sb.text.caption.copyWith(color: c.inkMuted),
            ),
          ),
        ],
      ],
    );
  }
}

class NestMapCard extends ConsumerWidget {
  const NestMapCard({super.key, required this.nest});

  final NestRecord nest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final d = t.nests.detail;
    final point = LatLng(nest.lat, nest.lon);
    final coordinates = SbFormat.coordinates(nest.lat, nest.lon);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbMiniMap(
          qaKey: NestsKeys.detailMap,
          height: 120,
          semanticLabel: d.exact_map,
          map: ExcludeSemantics(
            child: IgnorePointer(
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: point,
                  initialZoom: 16,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.none,
                  ),
                ),
                children: const [BusardTileLayer()],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        QaId(
          NestsKeys.detailCoordinates,
          child: SbPressable(
            semanticLabel: d.coordinates_semantic(value: coordinates),
            excludeChildSemantics: true,
            onLongPress: () async {
              await Clipboard.setData(ClipboardData(text: coordinates));
              if (context.mounted) {
                SbToast.show(
                  context,
                  message: d.coordinates_copied,
                  qaKey: NestsKeys.toast,
                );
              }
            },
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: sb.target),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  coordinates,
                  style: sb.text.mono.copyWith(color: sb.colors.inkMuted),
                ),
              ),
            ),
          ),
        ),
        SbButton(
          qaKey: NestsKeys.detailDirections,
          label: d.directions,
          kind: SbButtonKind.tonal,
          expanded: true,
          leading: const Icon(Icons.directions_rounded),
          onPressed: () => ref
              .read(externalNavigatorProvider)
              .open(
                externalNavigationUri(
                  nest.lat,
                  nest.lon,
                  defaultTargetPlatform,
                ),
              ),
        ),
      ],
    );
  }
}

class NestLifecycleCard extends StatelessWidget {
  const NestLifecycleCard({super.key, required this.data});

  final NestDetailData data;

  @override
  Widget build(BuildContext context) {
    final nest = data.nest;
    final status = nest.status;
    final l = t.nests.lifecycle;
    final dates = reachedDates(data.history);
    final labels = {
      'suspected': l.suspected,
      'located': l.located,
      'marked': l.marked,
      'protected': l.protected,
      'fledged': l.fledged,
      'fledged_cleared': l.fledged_cleared,
    };
    final failed = isFailureStatus(status);
    final index = sbLifecycleSteps.indexOf(status);
    final since = dates[status];
    final sinceText = since == null ? '' : l.since(date: _date(since));
    final String semantic;
    if (failed) {
      semantic = l.semantic_failed(
        status: nestStatusLabel(status),
        since: sinceText,
      );
    } else if (index >= sbLifecycleSteps.length - 1) {
      semantic = l.semantic_last(
        step: index + 1,
        status: nestStatusLabel(status),
        since: sinceText,
      );
    } else {
      semantic = l.semantic(
        step: index + 1,
        status: nestStatusLabel(status),
        since: sinceText,
        next: nestStatusLabel(sbLifecycleSteps[index + 1]),
      );
    }
    final cause = nest.str('failure_cause');
    final detail = [
      if (dates[status] != null) SbFormat.shortDate(dates[status]!.toLocal()),
      ?cause,
    ].join(' · ');
    return SbCard(
      qaKey: NestsKeys.detailLifecycle,
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
      child: SbLifecycle(
        status: status,
        labels: labels,
        reached: dates.keys.toSet(),
        dates: {
          for (final e in dates.entries)
            e.key: SbFormat.shortDate(e.value.toLocal()),
        },
        semanticLabel: semantic,
        failureLabel: failed ? nestStatusLabel(status) : null,
        failureDetail: failed && detail.isNotEmpty ? detail : null,
      ),
    );
  }
}

class NextStepCard extends StatelessWidget {
  const NextStepCard({
    super.key,
    required this.status,
    required this.transitions,
    required this.onTransition,
    this.compact = false,
  });

  final String status;
  final List<String> transitions;
  final ValueChanged<String> onTransition;
  final bool compact;

  Future<void> _pickOther(BuildContext context, List<String> options) async {
    final chosen = await showSbSheet<String>(
      context: context,
      title: t.nests.detail.other_status,
      builder: (sheetContext) => Column(
        children: [
          for (final s in options)
            SbListRow(
              qaKey: NestsKeys.transition(s),
              title: nestStatusLabel(s),
              chevron: true,
              onTap: () => Navigator.of(sheetContext).pop(s),
            ),
        ],
      ),
    );
    if (chosen != null) onTransition(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final d = t.nests.detail;
    final action = nextActionLabel(status);
    if (isFinalStatus(status)) {
      final failed = isFailureStatus(status);
      return SbCard(
        tone: failed ? SbTone.neutral : SbTone.success,
        qaKey: NestsKeys.detailNextStep,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              failed ? Icons.inventory_2_outlined : Icons.check_circle_rounded,
              color: failed ? c.inkMuted : c.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  QaId(
                    NestsKeys.detailNextAction,
                    child: Text(action, style: sb.text.titleSmall),
                  ),
                  Text(
                    failed ? d.closed_after_failure : d.ready_hint,
                    style: sb.text.bodySmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final natural = naturalTransition(status, transitions);
    final visible = [
      for (final s in transitions)
        if (s != natural &&
            (!compact ||
                (isFailureStatus(s) &&
                    (codes.nestStatusTransitions[status] ?? const []).contains(
                      s,
                    ))))
          s,
    ];
    final hidden = [
      for (final s in transitions)
        if (s != natural && !visible.contains(s)) s,
    ];
    SbButton button(String s, SbButtonKind kind, {bool expanded = false}) =>
        SbButton(
          label: d.transition_button(status: nestStatusLabel(s)),
          kind: kind,
          expanded: expanded,
          qaKey: NestsKeys.transition(s),
          onPressed: () => onTransition(s),
        );
    return SbFactGroup(
      qaKey: NestsKeys.detailNextStep,
      title: d.next_step,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3, right: 6),
              child: Icon(
                Icons.arrow_forward_rounded,
                size: scaledSize(context, 20),
                color: c.primary,
              ),
            ),
            Expanded(
              child: QaId(
                NestsKeys.detailNextAction,
                child: Text(action, style: sb.text.titleSmall),
              ),
            ),
          ],
        ),
        if (natural != null)
          button(
            natural,
            isFailureStatus(natural)
                ? SbButtonKind.dangerOutline
                : SbButtonKind.filled,
            expanded: true,
          ),
        if (visible.isNotEmpty)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                natural == null ? d.transitions : d.other_outcomes,
                style: sb.text.bodySmall.copyWith(color: c.inkMuted),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in visible)
                    button(
                      s,
                      isFailureStatus(s)
                          ? SbButtonKind.dangerOutline
                          : SbButtonKind.outline,
                    ),
                ],
              ),
            ],
          ),
        if (hidden.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: SbButton(
              label: d.other_status_button,
              kind: SbButtonKind.text,
              qaKey: NestsKeys.transitionOther,
              onPressed: () => _pickOther(context, hidden),
            ),
          ),
      ],
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.icon, required this.text, this.label});

  final SbIconData icon;
  final String text;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return Semantics(
      label: label ?? text,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SbIcon(icon, size: 20, color: sb.colors.inkMuted),
          const SizedBox(width: 6),
          Text(
            text,
            softWrap: false,
            style: sb.text.body.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class LayingGroup extends StatelessWidget {
  const LayingGroup({super.key, required this.nest});

  final NestRecord nest;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final d = t.nests.detail;
    final eggs = nest.integer('eggs_count');
    final chicks = nest.integer('chicks_max');
    final fledged = nest.integer('fledged_total');
    final f = t.nests.fields;
    final layingCode = nest.str('laying_code');
    final detail = <(String, String?)>[
      (f.laying_code, layingCode == null ? null : layingCodeLabel(layingCode)),
      (f.eggs_unhatched, _count('eggs_unhatched')),
      (f.chicks_dead_in_nest, _count('chicks_dead_in_nest')),
      (f.chicks_missing, _count('chicks_missing')),
      (f.chicks_ringed, _count('chicks_ringed')),
      (f.fledged_before_harvest, _count('fledged_before_harvest')),
      (f.fledged_after_harvest, _count('fledged_after_harvest')),
      (f.fledged_ringed, _count('fledged_ringed')),
      (f.dead_after_fledging, _count('dead_after_fledging')),
    ].where((r) => r.$2 != null).toList();
    final empty =
        eggs == null && chicks == null && fledged == null && detail.isEmpty;
    return SbFactGroup(
      qaKey: NestsKeys.detailLaying,
      title: d.laying_title,
      children: [
        if (empty)
          Text(
            d.laying_empty,
            style: sb.text.body.copyWith(color: sb.colors.inkMuted),
          )
        else ...[
          if (eggs != null || chicks != null || fledged != null)
            Wrap(
              spacing: 20,
              runSpacing: 8,
              children: [
                if (eggs != null)
                  _CountPill(
                    icon: SbIcons.egg,
                    text: d.eggs_n(n: eggs),
                  ),
                if (chicks != null)
                  _CountPill(
                    icon: SbIcons.chick,
                    text: d.chicks_max_n(n: chicks),
                  ),
                if (fledged != null)
                  _CountPill(
                    icon: SbIcons.statusFledged,
                    text: d.fledged_n(n: fledged),
                  ),
              ],
            ),
          if (detail.isNotEmpty)
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                for (final r in detail)
                  SizedBox(
                    width: sbTextScale(context) > 1.4 ? double.infinity : 150,
                    child: SbFact(label: r.$1, value: r.$2),
                  ),
              ],
            ),
        ],
      ],
    );
  }

  String? _count(String key) => nest.integer(key)?.toString();
}

class _TapRow extends StatelessWidget {
  const _TapRow({required this.body});

  final Widget body;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: sb.target),
      child: Row(
        children: [
          Expanded(child: body),
          Icon(
            Icons.chevron_right_rounded,
            size: scaledSize(context, 24),
            color: sb.colors.inkMuted,
          ),
        ],
      ),
    );
  }
}

class _RowDeleteButton extends StatelessWidget {
  const _RowDeleteButton({
    required this.qaKey,
    required this.label,
    required this.onTap,
  });

  final String qaKey;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: onTap,
        radius: 24,
        semanticLabel: label,
        excludeChildSemantics: true,
        child: SizedBox(
          width: sb.target,
          height: sb.target,
          child: Icon(Icons.delete_outline_rounded, color: sb.colors.inkMuted),
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({
    required this.qaKey,
    required this.label,
    required this.onTap,
  });

  final String qaKey;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SbButton(
      label: t.nests.detail.add,
      kind: SbButtonKind.text,
      leading: const Icon(Icons.add_rounded),
      semanticLabel: label,
      qaKey: qaKey,
      onPressed: onTap,
    );
  }
}

class VisitsGroup extends StatelessWidget {
  const VisitsGroup({
    super.key,
    required this.visits,
    required this.editable,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final List<VisitView> visits;
  final bool editable;
  final VoidCallback onAdd;
  final ValueChanged<VisitView> onEdit;
  final ValueChanged<VisitView> onDelete;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final d = t.nests.detail;
    return SbFactGroup(
      title: d.visits,
      action: editable
          ? _AddButton(
              qaKey: NestsKeys.visitAdd,
              label: d.add_visit,
              onTap: onAdd,
            )
          : null,
      children: [
        if (visits.isEmpty)
          Text(d.no_visits, style: sb.text.body.copyWith(color: c.inkMuted)),
        for (var i = 0; i < visits.length; i++)
          QaId(
            NestsKeys.visit(i),
            child: _VisitRow(
              visit: visits[i],
              editable: editable,
              deleteKey: NestsKeys.visitDelete(i),
              onTap: () => onEdit(visits[i]),
              onDelete: () => onDelete(visits[i]),
            ),
          ),
      ],
    );
  }
}

class _VisitRow extends StatelessWidget {
  const _VisitRow({
    required this.visit,
    required this.editable,
    required this.deleteKey,
    required this.onTap,
    required this.onDelete,
  });

  final VisitView visit;
  final bool editable;
  final String deleteKey;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final d = t.nests.detail;
    final date = SbFormat.dateTime(visit.visitedAt.toLocal());
    final eggs = visit.eggsSeen;
    final chicks = visit.chicksSeen;
    final notes = visit.notes;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          date,
          style: sb.text.label.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            _CountPill(
              icon: SbIcons.egg,
              text: eggs == null ? '—' : '×$eggs',
              label: eggs == null ? d.eggs_unknown : d.visit_eggs(n: eggs),
            ),
            _CountPill(
              icon: SbIcons.chick,
              text: chicks == null ? '—' : '×$chicks',
              label: chicks == null
                  ? d.chicks_unknown
                  : d.visit_chicks(n: chicks),
            ),
          ],
        ),
        if (notes != null && notes.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(notes, style: sb.text.bodySmall.copyWith(color: c.inkMuted)),
        ],
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: editable
              ? SbPressable(
                  onTap: onTap,
                  radius: SbRadius.xs,
                  semanticLabel: d.visit_semantic(
                    date: date,
                    eggs: eggs == null ? d.eggs_unknown : d.visit_eggs(n: eggs),
                    chicks: chicks == null
                        ? d.chicks_unknown
                        : d.visit_chicks(n: chicks),
                  ),
                  excludeChildSemantics: true,
                  child: _TapRow(body: body),
                )
              : body,
        ),
        if (editable)
          _RowDeleteButton(
            qaKey: deleteKey,
            label: d.delete_visit,
            onTap: onDelete,
          ),
      ],
    );
  }
}

class ChicksGroup extends StatelessWidget {
  const ChicksGroup({
    super.key,
    required this.chicks,
    required this.editable,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
  });

  final List<ChickView> chicks;
  final bool editable;
  final VoidCallback onAdd;
  final ValueChanged<ChickView> onEdit;
  final ValueChanged<ChickView> onDelete;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final d = t.nests.detail;
    return SbFactGroup(
      title: d.chicks,
      action: editable
          ? _AddButton(
              qaKey: NestsKeys.chickAdd,
              label: d.add_chick,
              onTap: onAdd,
            )
          : null,
      children: [
        if (chicks.isEmpty)
          Text(
            d.no_chicks,
            style: sb.text.body.copyWith(color: sb.colors.inkMuted),
          ),
        for (var i = 0; i < chicks.length; i++)
          QaId(
            NestsKeys.chick(i),
            child: _ChickRow(
              chick: chicks[i],
              editable: editable,
              deleteKey: NestsKeys.chickDelete(i),
              onTap: () => onEdit(chicks[i]),
              onDelete: () => onDelete(chicks[i]),
            ),
          ),
      ],
    );
  }
}

class _ChickRow extends StatelessWidget {
  const _ChickRow({
    required this.chick,
    required this.editable,
    required this.deleteKey,
    required this.onTap,
    required this.onDelete,
  });

  final ChickView chick;
  final bool editable;
  final String deleteKey;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final d = t.nests.detail;
    final ring = chick.ringNumber ?? '—';
    final measures = [
      chickSexLabel(chick.sex),
      if (chick.weightG != null) SbFormat.measure(chick.weightG!, 'g'),
      if (chick.wingMm != null)
        d.wing_n(value: SbFormat.measure(chick.wingMm!, 'mm')),
    ].join(' · ');
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(ring, style: sb.text.mono),
        Text(measures, style: sb.text.bodySmall),
        if (chick.ageDays != null)
          Text(
            (chick.sex == 'female' || chick.sex == 'female_probable'
                ? d.chick_age_line_female
                : d.chick_age_line)(
              days: chick.ageDays!,
              date: chick.birthOn == null
                  ? '—'
                  : isoDateShort(chick.birthOn) ?? chick.birthOn!,
            ),
            style: sb.text.caption.copyWith(color: c.inkMuted),
          ),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SbIcon(SbIcons.chick, size: 24, color: c.inkMuted),
        const SizedBox(width: 12),
        Expanded(
          child: editable
              ? SbPressable(
                  onTap: onTap,
                  radius: SbRadius.xs,
                  semanticLabel: d.chick_semantic(ring: ring),
                  excludeChildSemantics: true,
                  child: _TapRow(body: body),
                )
              : body,
        ),
        if (editable)
          _RowDeleteButton(
            qaKey: deleteKey,
            label: d.delete_chick,
            onTap: onDelete,
          ),
      ],
    );
  }
}

class ProtectionGroup extends StatelessWidget {
  const ProtectionGroup({super.key, required this.nest});

  final NestRecord nest;

  static bool hasContent(NestRecord nest) =>
      (nest.str('protection_method') ?? 'NON') != 'NON' ||
      nest.flag('stakes') ||
      nest.moves.isNotEmpty ||
      nest.str('protection_installed_on') != null ||
      nest.str('protection_removed_on') != null;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final d = t.nests.detail;
    final method = nest.str('protection_method') ?? 'NON';
    final installed = isoDateShort(nest.str('protection_installed_on'));
    final removed = isoDateShort(nest.str('protection_removed_on'));
    final code = method == 'NON'
        ? null
        : glossaryOptionCode('protection_method', method);
    final moves = nest.moves;
    final total =
        nest.integer('protection_moves_total_m') ??
        moves.fold<int>(0, (a, b) => a + b);
    final lines = [
      if (installed != null) d.protection_installed(date: installed),
      if (removed != null) d.protection_removed(date: removed),
    ];
    return SbFactGroup(
      qaKey: NestsKeys.detailProtection,
      title: d.protection,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SbIcon(SbIcons.stakeFence, size: 24, color: c.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: method == 'NON'
                          ? d.protection_none
                          : protectionMethodLabel(method),
                    ),
                    if (code != null)
                      TextSpan(
                        text: '  $code',
                        style: sb.text.caption.copyWith(color: c.inkMuted),
                      ),
                    if (lines.isNotEmpty)
                      TextSpan(text: ' · ${lines.join(' · ')}'),
                  ],
                ),
                style: sb.text.body,
              ),
            ),
          ],
        ),
        if (moves.isNotEmpty || nest.flag('stakes'))
          Text(
            [
              if (moves.isNotEmpty)
                d.protection_moves(
                  detail: moves.map((m) => _nbsp('$m m')).join(' + '),
                  total: _nbsp('$total m'),
                ),
              if (nest.flag('stakes')) '${d.stakes_done} ✓',
            ].join(' · '),
            style: sb.text.bodySmall.copyWith(color: c.inkMuted),
          ),
      ],
    );
  }
}

class FarmerGroup extends StatelessWidget {
  const FarmerGroup({super.key, required this.nest, required this.showContact});

  final NestRecord nest;
  final bool showContact;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    final d = t.nests.detail;
    final contact = nest.str('farmer_contact');
    final contacted = isoDateShort(nest.str('farmer_contacted_on'));
    final agreementCode = nest.str('farmer_agreement');
    final agreement = agreementCode == null
        ? d.agreement_unset
        : farmerAgreementLabel(agreementCode);
    return SbFactGroup(
      title: d.farmer,
      action: Semantics(
        label: d.farmer_private,
        image: true,
        child: Icon(Icons.lock_rounded, size: 20, color: c.inkMuted),
      ),
      children: [
        Row(
          children: [
            SbIcon(SbIcons.farmer, size: 24, color: c.inkMuted),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                [
                  d.farmer_agreement(value: agreement),
                  if (contacted != null) d.farmer_contacted(date: contacted),
                ].join(' · '),
                style: sb.text.body,
              ),
            ),
          ],
        ),
        if (showContact && contact != null)
          QaId(
            NestsKeys.detailFarmerContact,
            child: Text(
              d.farmer_contact(contact: contact),
              style: sb.text.body,
            ),
          ),
        if (showContact)
          Text(
            d.farmer_private,
            style: sb.text.caption.copyWith(color: c.inkMuted),
          ),
      ],
    );
  }
}

class InfoGroups extends ConsumerWidget {
  const InfoGroups({super.key, required this.nest});

  final NestRecord nest;

  String? _adult(String who) {
    final identity = nest.str('${who}_identity');
    if (identity == null || identity == 'unknown') return null;
    return [
      adultIdentityLabel(identity),
      ?nest.str('${who}_tag_code'),
      ?nest.str('${who}_ring'),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = t.nests.fields;
    final gazetteer = ref.watch(gazetteerProvider).value;
    String? date(String key) => isoDateShort(nest.str(key));
    final harvest = date('harvest_on');
    final sheetType = nest.str('sheet_type') ?? 'NID';
    final nestType = nest.str('nest_type') ?? 'birth';
    final insee = nest.str('commune_insee');
    final rows = <(String, String?, String?)>[
      (f.season_year, '${nest.seasonYear}', null),
      (
        f.sheet_type,
        sheetTypeLabel(sheetType),
        glossaryOptionCode('sheet_type', sheetType),
      ),
      (
        f.nest_type,
        nestTypeLabel(nestType),
        glossaryOptionCode('nest_type', nestType),
      ),
      (
        t.places.commune,
        insee == null || insee.isEmpty
            ? null
            : (gazetteer?.byInsee(insee)?.label ??
                  t.places.unknown_commune(insee: insee)),
        insee == null || insee.isEmpty
            ? null
            : t.nests.detail.insee(code: insee),
      ),
      (f.lieu_dit, nest.str('lieu_dit'), null),
      (
        f.habitat,
        nest.str('habitat') == null ? null : habitatLabel(nest.str('habitat')!),
        null,
      ),
      (f.pair_found_on, date('pair_found_on'), null),
      (f.nest_found_on, date('nest_found_on'), null),
      (f.first_visit_on, date('first_visit_on'), null),
      (f.laying_estimated_on, date('laying_estimated_on'), null),
      (f.fledging_on, date('fledging_on'), null),
      (
        f.harvest_on,
        harvest == null
            ? null
            : '$harvest (${datePrecisionLabel(nest.str('harvest_precision') ?? 'exact')})',
        null,
      ),
      (f.brood_stage, nest.str('brood_stage_first_visit'), null),
      (
        f.drone_used,
        nest.flag('drone_used')
            ? _drone(nest.integer('drone_flights') ?? 0)
            : null,
        null,
      ),
      (f.failure_cause, nest.str('failure_cause'), null),
      (f.male, _adult('male'), null),
      (f.female, _adult('female'), null),
    ];
    final facts = [
      for (final r in rows)
        if (r.$2 != null && r.$2!.isNotEmpty)
          SbFact(
            label: r.$1,
            value: r.$2,
            valueWidget: r.$3 == null ? null : _withCode(context, r.$2!, r.$3!),
          ),
    ];
    final remarks = nest.str('remarks');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbFactGroup(
          qaKey: NestsKeys.detailInfo,
          title: t.nests.detail.info,
          columns: 2,
          children: facts,
        ),
        if (remarks != null) ...[
          const SizedBox(height: 16),
          SbFactGroup(
            title: f.remarks,
            children: [Text(remarks, style: context.sb.text.body)],
          ),
        ],
      ],
    );
  }
}

String _drone(int flights) => switch (flights) {
  0 => t.nests.detail.drone_yes_none,
  1 => t.nests.detail.drone_yes_one,
  _ => t.nests.detail.drone_yes(n: flights),
};

Widget _withCode(BuildContext context, String value, String code) {
  final sb = context.sb;
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(text: value, style: sb.text.body),
        TextSpan(
          text: '  $code',
          style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
        ),
      ],
    ),
  );
}

class _PhotoImage extends ConsumerWidget {
  const _PhotoImage({required this.photo, required this.full});

  final NestPhotoView photo;
  final bool full;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final placeholder = ColoredBox(
      color: sb.colors.surfaceSunken,
      child: Icon(Icons.image_outlined, color: sb.colors.inkMuted),
    );
    final bytes = photo.bytes;
    final fit = full ? BoxFit.contain : BoxFit.cover;
    if (bytes != null) {
      return Image.memory(bytes, fit: fit, gaplessPlayback: true);
    }
    final url = full ? (photo.urlFull ?? photo.urlThumb) : photo.urlThumb;
    if (url == null) return placeholder;
    return ref
        .watch(nestPhotoBytesProvider(url))
        .when(
          data: (b) => Image.memory(b, fit: fit, gaplessPlayback: true),
          loading: () => placeholder,
          error: (_, _) => Semantics(
            label: t.nests.detail.photo_unavailable,
            child: placeholder,
          ),
        );
  }
}

class _MediaDelete extends StatelessWidget {
  const _MediaDelete({
    required this.qaKey,
    required this.label,
    required this.onTap,
  });

  final String qaKey;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Positioned(
      right: 0,
      top: 0,
      child: QaId(
        qaKey,
        child: SbPressable(
          onTap: onTap,
          radius: 24,
          semanticLabel: label,
          excludeChildSemantics: true,
          child: SizedBox(
            width: sb.target,
            height: sb.target,
            child: Center(
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: c.surfaceRaised,
                  shape: BoxShape.circle,
                  border: Border.all(color: c.lineStrong),
                ),
                child: Icon(Icons.close_rounded, size: 18, color: c.ink),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MediaAddTile extends StatelessWidget {
  const _MediaAddTile({
    required this.qaKey,
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.size,
    required this.onTap,
  });

  final String qaKey;
  final IconData icon;
  final String label;
  final String semanticLabel;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return QaId(
      qaKey,
      child: SbPressable(
        onTap: onTap,
        semanticLabel: semanticLabel,
        excludeChildSemantics: true,
        child: Container(
          width: size,
          constraints: BoxConstraints(minHeight: size),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SbRadius.s),
            border: Border.all(color: c.lineStrong, width: sb.borderWidth),
          ),
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: c.primary),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: sb.text.caption.copyWith(color: c.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class MediaGroup extends ConsumerWidget {
  const MediaGroup({
    super.key,
    required this.media,
    required this.editable,
    required this.canDelete,
    required this.onAddPhoto,
    required this.onDeletePhoto,
    required this.onAddVideo,
    required this.onDeleteVideo,
    this.preparingVideo,
  });

  final VoidCallback onAddVideo;
  final void Function(NestVideoView video, int index) onDeleteVideo;
  final double? preparingVideo;
  final NestMedia media;
  final bool editable;
  final bool Function(String? authorId) canDelete;
  final VoidCallback onAddPhoto;
  final void Function(NestPhotoView photo, int index) onDeletePhoto;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sb = context.sb;
    final c = sb.colors;
    final d = t.nests.detail;
    final photoLimit = media.photos.length >= maxNestPhotos;
    final videoLimit =
        media.videos.length + (preparingVideo == null ? 0 : 1) >= maxNestVideos;
    const thumb = 96.0;
    Widget tile(Widget child) => ClipRRect(
      borderRadius: BorderRadius.circular(SbRadius.s),
      child: SizedBox(width: thumb, height: thumb, child: child),
    );
    Widget backdrop(Widget child) => DecoratedBox(
      decoration: BoxDecoration(
        color: c.scrim,
        borderRadius: BorderRadius.circular(SbRadius.s),
      ),
      child: child,
    );
    final tiles = <Widget>[
      for (var i = 0; i < media.photos.length; i++)
        QaId(
          NestsKeys.photo(i),
          child: SizedBox(
            width: thumb,
            height: thumb,
            child: Stack(
              children: [
                Positioned.fill(
                  child: SbPressable(
                    onTap: () => _open(context, media.photos[i]),
                    semanticLabel: d.photo_label(n: i + 1),
                    excludeChildSemantics: true,
                    child: tile(
                      _PhotoImage(photo: media.photos[i], full: false),
                    ),
                  ),
                ),
                if (media.photos[i].underReview)
                  Positioned(
                    left: 4,
                    bottom: 4,
                    child: SbStatusPill(
                      label: d.under_review,
                      tone: SbTone.warning,
                    ),
                  ),
                if (editable && canDelete(media.photos[i].authorId))
                  _MediaDelete(
                    qaKey: NestsKeys.photoDelete(i),
                    label: d.photo_delete,
                    onTap: () => onDeletePhoto(media.photos[i], i),
                  ),
              ],
            ),
          ),
        ),
      for (var i = 0; i < media.videos.length; i++)
        QaId(
          NestsKeys.video(i),
          child: SizedBox(
            width: thumb,
            height: thumb,
            child: Stack(
              children: [
                Positioned.fill(
                  child: SbPressable(
                    onTap: () => openVideoPlayer(
                      context,
                      video: VideoRef(
                        id: media.videos[i].id,
                        durationMs: media.videos[i].durationMs ?? 0,
                        urlPosterThumb: media.videos[i].urlPosterThumb,
                        posterBytes: media.videos[i].posterBytes,
                        sent: media.videos[i].sent,
                      ),
                      authorId: media.videos[i].authorId,
                      canReport: false,
                    ),
                    semanticLabel: d.video_label(n: i + 1),
                    excludeChildSemantics: true,
                    child: tile(
                      Stack(
                        fit: StackFit.expand,
                        children: [
                          if (media.videos[i].posterBytes != null)
                            Image.memory(
                              media.videos[i].posterBytes!,
                              fit: BoxFit.cover,
                              gaplessPlayback: true,
                            )
                          else if (media.videos[i].urlPosterThumb != null)
                            _PhotoImage(
                              photo: NestPhotoView(
                                id: media.videos[i].id,
                                urlThumb: media.videos[i].urlPosterThumb,
                              ),
                              full: false,
                            )
                          else
                            ColoredBox(color: c.surfaceSunken),
                          Center(
                            child: backdrop(
                              Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.play_arrow_rounded,
                                  size: 32,
                                  color: c.onInverseSurface,
                                ),
                              ),
                            ),
                          ),
                          if (media.videos[i].durationMs != null)
                            Positioned(
                              right: 4,
                              bottom: 4,
                              child: backdrop(
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  child: Text(
                                    SbFormat.duration(
                                      media.videos[i].durationMs! ~/ 1000,
                                    ),
                                    style: sb.text.caption.copyWith(
                                      color: c.onInverseSurface,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (editable && canDelete(media.videos[i].authorId))
                  _MediaDelete(
                    qaKey: NestsKeys.videoDelete(i),
                    label: d.video_delete,
                    onTap: () => onDeleteVideo(media.videos[i], i),
                  ),
              ],
            ),
          ),
        ),
      if (preparingVideo != null)
        QaId(
          NestsKeys.videoPreparing,
          child: tile(
            Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: c.surfaceSunken),
                Center(
                  child: CircularProgressIndicator(
                    value: preparingVideo,
                    semanticsLabel: d.video_preparing,
                  ),
                ),
              ],
            ),
          ),
        ),
      if (editable && !videoLimit && !kIsWeb)
        _MediaAddTile(
          qaKey: NestsKeys.videoAdd,
          icon: Icons.videocam_outlined,
          label: d.video_add_short,
          semanticLabel: d.video_add,
          size: thumb,
          onTap: onAddVideo,
        ),
      if (editable && !photoLimit)
        _MediaAddTile(
          qaKey: NestsKeys.photoAdd,
          icon: Icons.add_a_photo_outlined,
          label: d.photo_add_short,
          semanticLabel: d.photo_add,
          size: thumb,
          onTap: onAddPhoto,
        ),
    ];
    return SbFactGroup(
      qaKey: NestsKeys.detailMedia,
      title: d.media,
      children: [
        if (tiles.isEmpty)
          Text(d.no_media, style: sb.text.body.copyWith(color: c.inkMuted))
        else
          Wrap(spacing: 8, runSpacing: 8, children: tiles),
        for (var i = 0; i < media.videos.length; i++)
          VideoSyncLine(
            videoId: media.videos[i].id,
            sent: media.videos[i].sent,
            syncError: media.videos[i].syncError,
            qaKey: NestsKeys.videoSync(i),
            removeQaKey: NestsKeys.videoSyncRemove(i),
            onRemove: () => onDeleteVideo(media.videos[i], i),
          ),
        Text(
          d.media_counts(
            photos: media.photos.length,
            maxPhotos: maxNestPhotos,
            videos: media.videos.length,
            maxVideos: maxNestVideos,
          ),
          style: sb.text.caption.copyWith(color: c.inkMuted),
        ),
        if (photoLimit)
          QaId(
            NestsKeys.photoLimit,
            child: Text(
              d.photo_limit(max: maxNestPhotos),
              style: sb.text.caption.copyWith(color: c.warning),
            ),
          ),
        if (videoLimit)
          QaId(
            NestsKeys.videoLimit,
            child: Text(
              d.video_limit(max: maxNestVideos),
              style: sb.text.caption.copyWith(color: c.warning),
            ),
          ),
      ],
    );
  }

  void _open(BuildContext context, NestPhotoView photo) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final colors = dialogContext.sb.colors;
        return Dialog.fullscreen(
          backgroundColor: colors.inverseSurface,
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  maxScale: 4,
                  child: Consumer(
                    builder: (context, ref, _) =>
                        _PhotoImage(photo: photo, full: true),
                  ),
                ),
              ),
              SafeArea(
                child: Align(
                  alignment: Alignment.topRight,
                  child: QaId(
                    'shell.close',
                    child: QaId(
                      NestsKeys.photoViewerClose,
                      child: IconButton(
                        tooltip: t.common.close,
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        icon: Icon(
                          Icons.close_rounded,
                          color: colors.onInverseSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class HistorySheet extends StatelessWidget {
  const HistorySheet({super.key, required this.events});

  final List<StatusEvent> events;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final c = sb.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < events.length; i++)
          QaId(
            NestsKeys.historyEvent(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SbNestBadge(
                    status: events[i].to,
                    size: 24,
                    reduceFinal: false,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_event(events[i]), style: sb.text.body),
                        if (_sub(events[i]) != null)
                          Text(
                            _sub(events[i])!,
                            style: sb.text.caption.copyWith(color: c.inkMuted),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  String _event(StatusEvent e) {
    final date = SbFormat.dateTime(e.changedAt.toLocal());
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

  String? _sub(StatusEvent e) {
    final parts = [
      ?e.actorPseudonym,
      if (e.note != null && e.note!.isNotEmpty) e.note!,
    ];
    return parts.isEmpty ? null : parts.join(' · ');
  }
}
