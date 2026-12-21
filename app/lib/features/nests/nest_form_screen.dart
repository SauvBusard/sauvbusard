import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/session.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/location_service.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/choice_field.dart';
import '../../i18n/strings.g.dart';
import '../capture/location_picker_screen.dart';
import 'form_widgets.dart';
import 'nest_draft.dart';
import 'nest_record.dart';
import 'nests_keys.dart';

List<ChoiceOption<String>> _options(
  Iterable<String> values,
  String Function(String) label,
) =>
    [
      for (final v in values)
        ChoiceOption(value: v, label: label(v), code: v),
    ];

class NestFormScreen extends ConsumerStatefulWidget {
  const NestFormScreen({super.key, this.editId});

  final String? editId;

  @override
  ConsumerState<NestFormScreen> createState() => _NestFormScreenState();
}

class _NestFormScreenState extends ConsumerState<NestFormScreen> {
  NestDraft? _draft;
  DateTime? _createdAt;
  bool _locating = false;
  bool _saving = false;
  final _moveIds = <int>[];
  var _nextMoveId = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    final editId = widget.editId;
    if (editId != null) {
      final row = await ref.read(nestsDaoProvider).nestById(editId);
      if (row == null || !mounted) return;
      final draft = NestDraft.fromRecord(NestRecord.fromRow(row));
      setState(() {
        _draft = draft;
        _createdAt = row.createdAt;
        _moveIds
          ..clear()
          ..addAll([for (final _ in draft.moves) _nextMoveId++]);
      });
      return;
    }
    final now = ref.read(clockProvider).now();
    setState(() {
      _draft = NestDraft(id: const Uuid().v7(), seasonYear: now.year);
      _createdAt = now;
    });
    await _locate();
  }

  Future<void> _locate() async {
    final draft = _draft;
    if (draft == null) return;
    setState(() => _locating = true);
    final service = ref.read(locationServiceProvider);
    GeoFix? fix;
    if (await service.ensurePermission() == LocationPermissionState.granted) {
      fix = await service.current();
    }
    if (!mounted) return;
    setState(() {
      _locating = false;
      if (fix != null) {
        draft
          ..lat = double.parse(fix.lat.toStringAsFixed(5))
          ..lon = double.parse(fix.lon.toStringAsFixed(5));
      }
    });
  }

  Future<void> _pick(NestDraft draft) async {
    final start = draft.hasLocation ? LatLng(draft.lat!, draft.lon!) : null;
    final picked = await context.push<LatLng>(
      '/location-picker',
      extra: LocationPickerArgs(initial: start),
    );
    if (picked == null || !mounted) return;
    setState(() {
      draft
        ..lat = double.parse(picked.latitude.toStringAsFixed(5))
        ..lon = double.parse(picked.longitude.toStringAsFixed(5));
    });
  }

  Future<void> _save(NestDraft draft) async {
    if (_saving || draft.errors().isNotEmpty) return;
    setState(() => _saving = true);
    final now = ref.read(clockProvider).now().toUtc();
    final me = ref.read(currentUserProvider);
    final isEdit = widget.editId != null;
    final companion = draft.toCompanion(
      now: now,
      createdAt: _createdAt ?? now,
      authorId: isEdit ? null : me?.id,
      authorPseudonym: isEdit ? null : me?.pseudonym,
      historyJson: isEdit
          ? null
          : jsonEncode([
              jsonDecode(
                encodeEvent(
                  id: const Uuid().v7(),
                  from: null,
                  to: draft.status,
                  at: now,
                  actor: me?.pseudonym,
                ),
              ),
            ]),
    );
    await ref.read(nestsDaoProvider).saveNest(companion, now: now);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: QaId(NestsKeys.formSaved, child: Text(t.nests.form.saved)),
      ),
    );
    context.go('/nests/${draft.id}');
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final isEdit = widget.editId != null;
    final title = isEdit ? t.nests.edit_title : t.nests.new_title;
    if (draft == null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final f = t.nests.fields;
    final theme = Theme.of(context);
    final errors = draft.errors();
    final warnings = draft.warnings();
    void update(VoidCallback change) => setState(change);

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: QaId(
        NestsKeys.formScreen,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FormSection(
              title: t.nests.sections.identity,
              children: [
                ChoiceField<String>(
                  qaKey: NestsKeys.formStatus,
                  label: f.status,
                  value: draft.status,
                  enabled: !isEdit,
                  options: _options(codes.nestStatuses, nestStatusLabel),
                  onChanged: (v) => update(() => draft.status = v),
                ),
                if (isEdit)
                  Text(
                    t.nests.form.status_locked,
                    style: theme.textTheme.bodySmall,
                  ),
                ChoiceField<String>(
                  qaKey: NestsKeys.formSheetType,
                  label: f.sheet_type,
                  value: draft.sheetType,
                  options: _options(codes.sheetTypes, sheetTypeLabel),
                  onChanged: (v) => update(() => draft.sheetType = v),
                ),
                ChoiceField<String>(
                  qaKey: NestsKeys.formNestType,
                  label: f.nest_type,
                  value: draft.nestType,
                  options: _options(codes.nestTypes, nestTypeLabel),
                  onChanged: (v) => update(() => draft.nestType = v),
                ),
                ChoiceField<String>(
                  qaKey: NestsKeys.formSpecies,
                  label: f.species,
                  value: draft.species,
                  options: _options(codes.species, speciesLabel),
                  onChanged: (v) => update(() => draft.species = v),
                ),
                FormText(
                  qaKey: NestsKeys.formSeasonYear,
                  label: f.season_year,
                  value: '${draft.seasonYear}',
                  number: true,
                  onChanged: (v) => update(
                    () => draft.seasonYear = int.tryParse(v) ?? 0,
                  ),
                ),
                FormText(
                  qaKey: NestsKeys.formLocalCode,
                  label: f.local_code,
                  value: draft.localCode,
                  onChanged: (v) => update(() => draft.localCode = v),
                ),
                FormText(
                  qaKey: NestsKeys.formCommuneInsee,
                  label: f.commune_insee,
                  value: draft.communeInsee,
                  upper: true,
                  onChanged: (v) => update(() => draft.communeInsee = v),
                ),
                FormText(
                  qaKey: NestsKeys.formLieuDit,
                  label: f.lieu_dit,
                  value: draft.lieuDit,
                  onChanged: (v) => update(() => draft.lieuDit = v),
                ),
                ChoiceField<String>(
                  qaKey: NestsKeys.formHabitat,
                  label: f.habitat,
                  value: draft.habitat,
                  options: [
                    ChoiceOption(
                      value: '',
                      label: f.habitat_none,
                      code: 'none',
                    ),
                    ..._options(codes.habitats, habitatLabel),
                  ],
                  onChanged: (v) => update(() => draft.habitat = v),
                ),
                _LocationBlock(
                  draft: draft,
                  locating: _locating,
                  onPick: () => _pick(draft),
                  onGps: _locate,
                ),
              ],
            ),
            FormSection(
              title: t.nests.sections.dates,
              children: [
                FormDate(
                  qaKey: NestsKeys.formPairFoundOn,
                  label: f.pair_found_on,
                  value: draft.pairFoundOn,
                  onChanged: (v) => update(() => draft.pairFoundOn = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formNestFoundOn,
                  label: f.nest_found_on,
                  value: draft.nestFoundOn,
                  onChanged: (v) => update(() => draft.nestFoundOn = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formFirstVisitOn,
                  label: f.first_visit_on,
                  value: draft.firstVisitOn,
                  onChanged: (v) => update(() => draft.firstVisitOn = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formLayingEstimatedOn,
                  label: f.laying_estimated_on,
                  value: draft.layingEstimatedOn,
                  onChanged: (v) => update(() => draft.layingEstimatedOn = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formFledgingOn,
                  label: f.fledging_on,
                  value: draft.fledgingOn,
                  onChanged: (v) => update(() => draft.fledgingOn = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formHarvestOn,
                  label: f.harvest_on,
                  value: draft.harvestOn,
                  onChanged: (v) => update(() => draft.harvestOn = v),
                ),
                ChoiceField<String>(
                  qaKey: NestsKeys.formHarvestPrecision,
                  label: f.harvest_precision,
                  value: draft.harvestPrecision,
                  options: _options(codes.datePrecisions, datePrecisionLabel),
                  onChanged: (v) => update(() => draft.harvestPrecision = v),
                ),
                FormText(
                  qaKey: NestsKeys.formBroodStage,
                  label: f.brood_stage,
                  value: draft.broodStage,
                  onChanged: (v) => update(() => draft.broodStage = v),
                ),
              ],
            ),
            FormSection(
              title: t.nests.sections.laying,
              children: [
                FormSwitch(
                  qaKey: NestsKeys.formDroneUsed,
                  label: f.drone_used,
                  value: draft.droneUsed,
                  onChanged: (v) => update(() => draft.droneUsed = v),
                ),
                FormText(
                  qaKey: NestsKeys.formDroneFlights,
                  label: f.drone_flights,
                  value: draft.droneFlights,
                  number: true,
                  onChanged: (v) => update(() => draft.droneFlights = v),
                ),
                FormText(
                  qaKey: NestsKeys.formEggsCount,
                  label: f.eggs_count,
                  value: draft.eggsCount,
                  number: true,
                  onChanged: (v) => update(() => draft.eggsCount = v),
                ),
                ChoiceField<String>(
                  qaKey: NestsKeys.formLayingCode,
                  label: f.laying_code,
                  value: draft.layingCode,
                  options: [
                    ChoiceOption(value: '', label: f.laying_none, code: 'none'),
                    ..._options(codes.layingCodes, (c) => c),
                  ],
                  onChanged: (v) => update(() => draft.layingCode = v),
                ),
                FormText(
                  qaKey: NestsKeys.formEggsUnhatched,
                  label: f.eggs_unhatched,
                  value: draft.eggsUnhatched,
                  number: true,
                  onChanged: (v) => update(() => draft.eggsUnhatched = v),
                ),
              ],
            ),
            FormSection(
              title: t.nests.sections.chicks,
              children: [
                FormText(
                  qaKey: NestsKeys.formChicksMax,
                  label: f.chicks_max,
                  value: draft.chicksMax,
                  number: true,
                  onChanged: (v) => update(() => draft.chicksMax = v),
                ),
                FormText(
                  qaKey: NestsKeys.formChicksDeadInNest,
                  label: f.chicks_dead_in_nest,
                  value: draft.chicksDeadInNest,
                  number: true,
                  onChanged: (v) => update(() => draft.chicksDeadInNest = v),
                ),
                FormText(
                  qaKey: NestsKeys.formChicksMissing,
                  label: f.chicks_missing,
                  value: draft.chicksMissing,
                  number: true,
                  onChanged: (v) => update(() => draft.chicksMissing = v),
                ),
                FormText(
                  qaKey: NestsKeys.formChicksRinged,
                  label: f.chicks_ringed,
                  value: draft.chicksRinged,
                  number: true,
                  onChanged: (v) => update(() => draft.chicksRinged = v),
                ),
                FormText(
                  qaKey: NestsKeys.formFledgedBeforeHarvest,
                  label: f.fledged_before_harvest,
                  value: draft.fledgedBeforeHarvest,
                  number: true,
                  onChanged: (v) => update(() => draft.fledgedBeforeHarvest = v),
                ),
                FormText(
                  qaKey: NestsKeys.formFledgedAfterHarvest,
                  label: f.fledged_after_harvest,
                  value: draft.fledgedAfterHarvest,
                  number: true,
                  onChanged: (v) => update(() => draft.fledgedAfterHarvest = v),
                ),
                QaId(
                  NestsKeys.formFledgedTotal,
                  child: Text(
                    f.fledged_total(total: '${draft.fledgedTotal ?? 0}'),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                FormText(
                  qaKey: NestsKeys.formFledgedRinged,
                  label: f.fledged_ringed,
                  value: draft.fledgedRinged,
                  number: true,
                  onChanged: (v) => update(() => draft.fledgedRinged = v),
                ),
                FormText(
                  qaKey: NestsKeys.formDeadAfterFledging,
                  label: f.dead_after_fledging,
                  value: draft.deadAfterFledging,
                  number: true,
                  onChanged: (v) => update(() => draft.deadAfterFledging = v),
                ),
                FormText(
                  qaKey: NestsKeys.formFailureCause,
                  label: f.failure_cause,
                  value: draft.failureCause,
                  onChanged: (v) => update(() => draft.failureCause = v),
                ),
              ],
            ),
            FormSection(
              title: t.nests.sections.protection,
              children: [
                ChoiceField<String>(
                  qaKey: NestsKeys.formProtectionMethod,
                  label: f.protection_method,
                  value: draft.protectionMethod,
                  options: _options(
                    codes.protectionMethods,
                    protectionMethodLabel,
                  ),
                  onChanged: (v) => update(() => draft.protectionMethod = v),
                ),
                FormSwitch(
                  qaKey: NestsKeys.formStakes,
                  label: f.stakes,
                  value: draft.stakes,
                  onChanged: (v) => update(() => draft.stakes = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formProtectionInstalledOn,
                  label: f.protection_installed_on,
                  value: draft.protectionInstalledOn,
                  onChanged: (v) => update(() => draft.protectionInstalledOn = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formProtectionRemovedOn,
                  label: f.protection_removed_on,
                  value: draft.protectionRemovedOn,
                  onChanged: (v) => update(() => draft.protectionRemovedOn = v),
                ),
                Text(f.moves, style: theme.textTheme.titleSmall),
                for (var i = 0; i < draft.moves.length; i++)
                  Row(
                    key: ValueKey('move-row-${_moveIds[i]}'),
                    children: [
                      Expanded(
                        child: FormText(
                          qaKey: NestsKeys.formMove(i),
                          label: f.move(n: '${i + 1}'),
                          value: draft.moves[i],
                          number: true,
                          onChanged: (v) => update(() => draft.moves[i] = v),
                        ),
                      ),
                      QaId(
                        NestsKeys.formMoveRemove(i),
                        child: IconButton(
                          tooltip: f.move_remove,
                          icon: const Icon(Icons.remove_circle_outline),
                          onPressed: () => update(() {
                            draft.moves.removeAt(i);
                            _moveIds.removeAt(i);
                          }),
                        ),
                      ),
                    ],
                  ),
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    QaId(
                      NestsKeys.formMoveAdd,
                      child: OutlinedButton.icon(
                        onPressed: draft.moves.length >= 6
                            ? null
                            : () => update(() {
                                  draft.moves.add('');
                                  _moveIds.add(_nextMoveId++);
                                }),
                        icon: const Icon(Icons.add),
                        label: Text(f.move_add),
                      ),
                    ),
                    QaId(
                      NestsKeys.formMovesTotal,
                      child: Text(
                        f.moves_total(total: '${draft.movesTotal}'),
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            FormSection(
              title: t.nests.sections.adults,
              children: [
                Text(f.male, style: theme.textTheme.titleSmall),
                ChoiceField<String>(
                  qaKey: NestsKeys.formMaleIdentity,
                  label: f.identity,
                  value: draft.maleIdentity,
                  options: _options(codes.adultIdentities, adultIdentityLabel),
                  onChanged: (v) => update(() => draft.maleIdentity = v),
                ),
                FormText(
                  qaKey: NestsKeys.formMaleTagCode,
                  label: f.tag_code,
                  value: draft.maleTagCode,
                  upper: true,
                  onChanged: (v) => update(() => draft.maleTagCode = v),
                ),
                FormText(
                  qaKey: NestsKeys.formMaleRing,
                  label: f.ring,
                  value: draft.maleRing,
                  onChanged: (v) => update(() => draft.maleRing = v),
                ),
                FormSwitch(
                  qaKey: NestsKeys.formMaleMelanistic,
                  label: f.melanistic,
                  value: draft.maleMelanistic,
                  onChanged: (v) => update(() => draft.maleMelanistic = v),
                ),
                Text(f.female, style: theme.textTheme.titleSmall),
                ChoiceField<String>(
                  qaKey: NestsKeys.formFemaleIdentity,
                  label: f.identity,
                  value: draft.femaleIdentity,
                  options: _options(codes.adultIdentities, adultIdentityLabel),
                  onChanged: (v) => update(() => draft.femaleIdentity = v),
                ),
                FormText(
                  qaKey: NestsKeys.formFemaleTagCode,
                  label: f.tag_code,
                  value: draft.femaleTagCode,
                  upper: true,
                  onChanged: (v) => update(() => draft.femaleTagCode = v),
                ),
                FormText(
                  qaKey: NestsKeys.formFemaleRing,
                  label: f.ring,
                  value: draft.femaleRing,
                  onChanged: (v) => update(() => draft.femaleRing = v),
                ),
                FormSwitch(
                  qaKey: NestsKeys.formFemaleMelanistic,
                  label: f.melanistic,
                  value: draft.femaleMelanistic,
                  onChanged: (v) => update(() => draft.femaleMelanistic = v),
                ),
              ],
            ),
            FormSection(
              title: t.nests.sections.farmer,
              children: [
                ChoiceField<String>(
                  qaKey: NestsKeys.formFarmerAgreement,
                  label: f.farmer_agreement,
                  value: draft.farmerAgreement,
                  options: _options(
                    codes.farmerAgreements,
                    farmerAgreementLabel,
                  ),
                  onChanged: (v) => update(() => draft.farmerAgreement = v),
                ),
                FormDate(
                  qaKey: NestsKeys.formFarmerContactedOn,
                  label: f.farmer_contacted_on,
                  value: draft.farmerContactedOn,
                  onChanged: (v) => update(() => draft.farmerContactedOn = v),
                ),
                FormText(
                  qaKey: NestsKeys.formFarmerContact,
                  label: f.farmer_contact,
                  value: draft.farmerContact,
                  onChanged: (v) => update(() => draft.farmerContact = v),
                ),
                FormText(
                  qaKey: NestsKeys.formRemarks,
                  label: f.remarks,
                  value: draft.remarks,
                  maxLines: 4,
                  onChanged: (v) => update(() => draft.remarks = v),
                ),
              ],
            ),
            if (warnings.isNotEmpty) ...[
              const SizedBox(height: 16),
              QaId(
                NestsKeys.formWarning,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber,
                        color: theme.colorScheme.onTertiaryContainer,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          t.nests.form.warning(items: warnings.join(', ')),
                          style: TextStyle(
                            color: theme.colorScheme.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (errors.isNotEmpty) ...[
              const SizedBox(height: 16),
              QaId(
                NestsKeys.formValidationError,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in errors)
                      Text(e, style: TextStyle(color: theme.colorScheme.error)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            QaId(
              NestsKeys.formSave,
              child: FilledButton.icon(
                onPressed: errors.isEmpty && !_saving ? () => _save(draft) : null,
                icon: const Icon(Icons.check),
                label: Text(t.common.save),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class _LocationBlock extends StatelessWidget {
  const _LocationBlock({
    required this.draft,
    required this.locating,
    required this.onPick,
    required this.onGps,
  });

  final NestDraft draft;
  final bool locating;
  final VoidCallback onPick;
  final VoidCallback onGps;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.nests.fields.location, style: theme.textTheme.titleSmall),
        const SizedBox(height: 4),
        if (draft.hasLocation)
          QaId(
            NestsKeys.formLocation,
            child: Text(
              t.nests.form.location_value(
                lat: draft.lat!.toStringAsFixed(5),
                lon: draft.lon!.toStringAsFixed(5),
              ),
              style: theme.textTheme.titleMedium,
            ),
          )
        else if (locating)
          Text(t.nests.form.gps_locating)
        else
          QaId(
            NestsKeys.formGpsDenied,
            child: Text(
              t.nests.form.gps_denied,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            QaId(
              NestsKeys.formLocationPick,
              child: OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.edit_location_alt),
                label: Text(t.nests.form.pick),
              ),
            ),
            QaId(
              NestsKeys.formLocationGps,
              child: TextButton.icon(
                onPressed: locating ? null : onGps,
                icon: const Icon(Icons.my_location),
                label: Text(t.nests.form.retry_gps),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
