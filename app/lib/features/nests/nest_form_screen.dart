import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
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
import '../../core/reference/territory.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../capture/location_picker_screen.dart';
import '../glossary/field_help.dart';
import '../glossary/glossary_data.dart';
import 'form_widgets.dart';
import 'nest_draft.dart';
import 'nest_jump_bar.dart';
import 'nest_record.dart';
import 'nests_keys.dart';
import 'place_autofill.dart';
import 'commune_field.dart';
import 'place_block.dart';
import 'places.dart';

List<SbChoice<String>> _choices(
  Iterable<String> values,
  String Function(String) label, {
  String? noneLabel,
}) =>
    [
      if (noneLabel != null)
        SbChoice(value: '', label: noneLabel, code: 'none'),
      for (final v in values) SbChoice(value: v, label: label(v), code: v),
    ];

List<SbOption<String>> _options(
  Iterable<String> values,
  String Function(String) label, {
  String? noneLabel,
}) =>
    [
      if (noneLabel != null)
        SbOption(value: '', label: noneLabel, code: 'none'),
      for (final v in values) SbOption(value: v, label: label(v), code: v),
    ];

List<SbChoice<String>> _listChoices(
  String list,
  Iterable<String> values,
  String Function(String) label, {
  String? noneLabel,
  bool caption = false,
}) =>
    [
      if (noneLabel != null)
        SbChoice(value: '', label: noneLabel, code: 'none'),
      for (final v in values)
        SbChoice(
          value: v,
          label: label(v),
          short: caption ? glossaryOptionCode(list, v) : null,
          code: v,
        ),
    ];

List<SbOption<String>> _listOptions(
  String list,
  Iterable<String> values,
  String Function(String) label, {
  String? noneLabel,
}) =>
    [
      if (noneLabel != null)
        SbOption(value: '', label: noneLabel, code: 'none'),
      for (final v in values)
        SbOption(
          value: v,
          label: label(v),
          subtitle: glossaryOptionCode(list, v),
          code: v,
        ),
    ];

String _speciesShort(String label) {
  final bare = label
      .replaceFirst('Busard ', '')
      .replaceFirst(RegExp(r'^(des|de) '), '');
  return bare.isEmpty ? label : '${bare[0].toUpperCase()}${bare.substring(1)}';
}

class NestPrefill {
  const NestPrefill({this.species, this.lat, this.lon, this.foundOn});

  final String? species;
  final double? lat;
  final double? lon;
  final DateTime? foundOn;
}

class NestFormScreen extends ConsumerStatefulWidget {
  const NestFormScreen({super.key, this.editId, this.prefill});

  final String? editId;
  final NestPrefill? prefill;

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
  final _scroll = ScrollController();
  final _listKey = GlobalKey();
  final _sectionKeys = {for (final s in nestFormSections) s: GlobalKey()};
  var _active = nestFormSections.first;
  var _jumping = false;
  final _places = PlaceAutofill();
  var _pendingFill = false;
  var _searching = false;
  String? _onlineError;
  List<({String? code, int year})> _mine = const [];

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_trackSection);
    ref.listenManual(gazetteerProvider, (_, next) {
      if (next.hasValue && mounted) setState(_runAutofill);
    });
    _clearToasts();
    unawaited(_init());
  }

  @override
  void dispose() {
    _scroll
      ..removeListener(_trackSection)
      ..dispose();
    super.dispose();
  }

  void _clearToasts() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
  }

  void _trackSection() {
    if (_jumping || !_scroll.hasClients) return;
    final listBox = _listKey.currentContext?.findRenderObject();
    if (listBox is! RenderBox || !listBox.attached) return;
    final top = listBox.localToGlobal(Offset.zero).dy;
    var current = nestFormSections.first;
    for (final s in nestFormSections) {
      final box = _sectionKeys[s]!.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      if (box.localToGlobal(Offset.zero).dy - top <= 60) current = s;
    }
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 4) {
      current = nestFormSections.last;
    }
    if (current != _active) setState(() => _active = current);
  }

  Future<void> _jump(String section) async {
    final target = _sectionKeys[section]?.currentContext;
    if (target == null) return;
    setState(() {
      _active = section;
      _jumping = true;
    });
    await Scrollable.ensureVisible(
      target,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
    );
    if (mounted) setState(() => _jumping = false);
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
        _runAutofill();
      });
      return;
    }
    final now = ref.read(clockProvider).now();
    final me = ref.read(currentUserProvider);
    if (me != null) {
      final db = ref.read(appDatabaseProvider);
      final rows = await (db.select(db.nests)
            ..where((n) => n.authorId.equals(me.id) & n.deletedAt.isNull()))
          .get();
      _mine = [for (final r in rows) (code: r.localCode, year: r.seasonYear)];
    }
    if (!mounted) return;
    final prefill = widget.prefill;
    final draft = NestDraft(
      id: const Uuid().v7(),
      seasonYear: prefill?.foundOn?.year ?? now.year,
    );
    if (prefill != null) {
      final species = prefill.species;
      if (species != null && species != 'unknown') draft.species = species;
      if (prefill.lat != null && prefill.lon != null) {
        draft
          ..lat = prefill.lat
          ..lon = prefill.lon;
      }
      final foundOn = prefill.foundOn;
      if (foundOn != null) draft.nestFoundOn = SbFormat.isoDate(foundOn);
    }
    setState(() {
      _draft = draft;
      _createdAt = now;
      if (draft.hasLocation) {
        _pendingFill = true;
        _runAutofill();
      }
    });
    if (!draft.hasLocation) await _locate();
  }

  void _runAutofill({bool force = false}) {
    final draft = _draft;
    final g = ref.read(gazetteerProvider).value;
    if (draft == null || !draft.hasLocation || g == null) return;
    final found = g.lookup(draft.lat!, draft.lon!);
    if (_pendingFill || force) {
      _places.apply(draft, found, force: force, localCode: _localCode(draft));
    } else {
      _places.observe(found);
    }
    _pendingFill = false;
    _onlineError = null;
  }

  String Function(String)? _localCode(NestDraft draft) => widget.editId == null
      ? (name) => suggestLocalCode(
            communeName: name,
            seasonYear: draft.seasonYear,
            mine: _mine,
          )
      : null;

  void _positionChanged() {
    _pendingFill = true;
    _runAutofill();
  }

  Future<void> _online(NestDraft draft) async {
    setState(() {
      _searching = true;
      _onlineError = null;
    });
    Place? found;
    String? error;
    try {
      found = await ref
          .read(onlinePlaceLookupProvider)
          .lookup(draft.lat!, draft.lon!);
      if (found == null) error = t.places.online_none;
    } on Object {
      error = t.places.online_error;
    }
    if (!mounted) return;
    setState(() {
      _searching = false;
      _onlineError = error;
      if (found != null) {
        _places.apply(draft, found, force: true, localCode: _localCode(draft));
      }
    });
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
        _positionChanged();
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
      _positionChanged();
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
    SbToast.show(
      context,
      message: t.nests.form.saved,
      qaKey: NestsKeys.formSaved,
    );
    context.go('/nests/${draft.id}');
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/nests');
    }
  }

  PreferredSizeWidget _bar(String title) => SbAppBar.preferred(
        context,
        SbAppBar(
          title: title,
          leading: SbLeading.close,
          onLeading: _close,
          leadingLabel: t.common.close,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final isEdit = widget.editId != null;
    final title = isEdit ? t.nests.edit_title : t.nests.new_title;
    final sb = context.sb;
    if (draft == null) {
      return Scaffold(
        appBar: _bar(title),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: SbSkeleton(kind: SbSkeletonKind.list, count: 4),
        ),
      );
    }
    final f = t.nests.fields;
    final errors = draft.errors();
    final warnings = draft.warnings();
    final fieldWarnings = {
      for (final e in draft.fieldWarnings().entries)
        e.key: t.nests.form.warning(items: e.value),
    };
    void update(VoidCallback change) => setState(change);
    final canSave = errors.isEmpty && !_saving;
    final gazetteer = ref.watch(gazetteerProvider).value;
    final found = _places.place;
    final insee = draft.communeInsee.trim().toUpperCase();
    final commune = gazetteer?.byInsee(insee) ??
        (found?.commune.insee == insee ? found?.commune : null);
    final lieuDitDistance = found?.lieuDit?.distanceM;

    Widget moveRow(int i) => Row(
          key: ValueKey('move-row-${_moveIds[i]}'),
          crossAxisAlignment: CrossAxisAlignment.end,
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
            const SizedBox(width: 4),
            sbQa(
              NestsKeys.formMoveRemove(i),
              SbPressable(
                radius: 24,
                semanticLabel: f.move_remove,
                excludeChildSemantics: true,
                onTap: () => update(() {
                  draft.moves.removeAt(i);
                  _moveIds.removeAt(i);
                }),
                child: SizedBox(
                  width: sb.target,
                  height: sb.target + 4,
                  child: Icon(
                    Icons.remove_circle_outline_rounded,
                    color: sb.colors.danger,
                  ),
                ),
              ),
            ),
          ],
        );

    Widget adult({
      required String heading,
      required String identityKey,
      required String identity,
      required ValueChanged<String> onIdentity,
      required String tagKey,
      required String tag,
      required ValueChanged<String> onTag,
      required String ringKey,
      required String ring,
      required ValueChanged<String> onRing,
      required String melanisticKey,
      required bool melanistic,
      required ValueChanged<bool> onMelanistic,
    }) =>
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(heading, style: sb.text.titleSmall),
            const SizedBox(height: 12),
            FormChoice<String>(
              qaKey: identityKey,
              label: f.identity,
              value: identity,
              perRow: 2,
              helpId: 'adult_identity',
              choices: _listChoices('adult_identity', codes.adultIdentities, adultIdentityLabel),
              onChanged: onIdentity,
            ),
            const SizedBox(height: 16),
            FormText(
              qaKey: tagKey,
              label: f.tag_code,
              value: tag,
              mono: true,
              helpId: 'tag_code',
              onChanged: onTag,
            ),
            const SizedBox(height: 16),
            FormText(qaKey: ringKey, label: f.ring, value: ring, onChanged: onRing),
            const SizedBox(height: 16),
            FormSwitch(
              qaKey: melanisticKey,
              label: f.melanistic,
              value: melanistic,
              helpId: 'melanistic',
              onChanged: onMelanistic,
            ),
          ],
        );

    final sections = <String, List<Widget>>{
      'essential': [
        FormPick<String>(
          qaKey: NestsKeys.formStatus,
          label: f.status,
          value: draft.status,
          enabled: !isEdit,
          helpId: 'status',
          options: _options(codes.nestStatuses, nestStatusLabel),
          onChanged: (v) => update(() => draft.status = v),
        ),
        if (isEdit)
          Text(
            t.nests.form.status_locked,
            style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
          ),
        FormChoice<String>(
          qaKey: NestsKeys.formSpecies,
          label: f.species,
          value: draft.species,
          perRow: 2,
          choices: [
            for (final v in codes.species)
              SbChoice(
                value: v,
                label: speciesLabel(v),
                short: _speciesShort(speciesLabel(v)),
                code: v,
              ),
          ],
          onChanged: (v) => update(() => draft.species = v),
        ),
        _LocationBlock(
          draft: draft,
          locating: _locating,
          onPick: () => _pick(draft),
          onGps: _locate,
        ),
        PlaceBlock(
          draft: draft,
          autofill: _places,
          ready: gazetteer != null,
          searching: _searching,
          onlineError: _onlineError,
          onFill: () => update(() => _runAutofill(force: true)),
          onOnline: () => _online(draft),
          territoryLabel: ref.watch(territoryProvider).label,
        ),
        FormChoice<String>(
          qaKey: NestsKeys.formSheetType,
          label: f.sheet_type,
          value: draft.sheetType,
          tiles: true,
          helpId: 'sheet_type',
          choices: _listChoices(
            'sheet_type',
            codes.sheetTypes,
            sheetTypeLabel,
            caption: true,
          ),
          onChanged: (v) => update(() => draft.sheetType = v),
        ),
        FormChoice<String>(
          qaKey: NestsKeys.formNestType,
          label: f.nest_type,
          value: draft.nestType,
          perRow: 2,
          tiles: true,
          helpId: 'nest_type',
          choices: _listChoices(
            'nest_type',
            codes.nestTypes,
            nestTypeLabel,
            caption: true,
          ),
          onChanged: (v) => update(() => draft.nestType = v),
        ),
        FormText(
          qaKey: NestsKeys.formSeasonYear,
          label: f.season_year,
          value: '${draft.seasonYear}',
          number: true,
          errorText: draft.seasonYear < 1990 || draft.seasonYear > 2100
              ? t.nests.validation.year
              : null,
          onChanged: (v) => update(() => draft.seasonYear = int.tryParse(v) ?? 0),
        ),
        FormText(
          qaKey: NestsKeys.formLocalCode,
          label: f.local_code,
          value: draft.localCode,
          mono: true,
          helpId: 'local_code',
          helper: _places.isAuto(PlaceField.localCode, draft.localCode)
              ? t.places.local_code_auto
              : null,
          onChanged: (v) => update(() => draft.localCode = v),
        ),
        CommuneField(
          gazetteer: gazetteer,
          departements: ref.watch(territoryProvider).codes.toSet(),
          insee: draft.communeInsee,
          commune: commune,
          auto: _places.isAuto(PlaceField.commune, draft.communeInsee),
          onPick: (v) => update(() {
            draft.communeInsee = v;
            _places.markEdited(PlaceField.commune);
          }),
        ),
        FormText(
          qaKey: NestsKeys.formLieuDit,
          label: f.lieu_dit,
          value: draft.lieuDit,
          helper: lieuDitDistance != null &&
                  _places.isAuto(PlaceField.lieuDit, draft.lieuDit)
              ? t.places.lieu_dit_auto(distance: distanceLabel(lieuDitDistance))
              : null,
          onChanged: (v) => update(() => draft.lieuDit = v),
        ),
        FormPick<String>(
          qaKey: NestsKeys.formHabitat,
          label: f.habitat,
          value: draft.habitat,
          emptyLabel: f.habitat_none,
          helpId: 'habitat',
          options: _listOptions(
            'habitat',
            codes.habitats,
            habitatLabel,
            noneLabel: f.habitat_none,
          ),
          onChanged: (v) => update(() => draft.habitat = v),
        ),
      ],
      'dates': [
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
          helpId: 'harvest_on',
          label: f.harvest_on,
          value: draft.harvestOn,
          onChanged: (v) => update(() => draft.harvestOn = v),
        ),
        FormChoice<String>(
          qaKey: NestsKeys.formHarvestPrecision,
          label: f.harvest_precision,
          value: draft.harvestPrecision,
          perRow: 1,
          helpId: 'harvest_precision',
          choices: _listChoices('date_precision', codes.datePrecisions, datePrecisionLabel),
          onChanged: (v) => update(() => draft.harvestPrecision = v),
        ),
        FormText(
          qaKey: NestsKeys.formBroodStage,
          label: f.brood_stage,
          value: draft.broodStage,
          helpId: 'brood_stage',
          onChanged: (v) => update(() => draft.broodStage = v),
        ),
      ],
      'laying': [
        FormSwitch(
          qaKey: NestsKeys.formDroneUsed,
          helpId: 'drone_used',
          label: f.drone_used,
          value: draft.droneUsed,
          onChanged: (v) => update(() => draft.droneUsed = v),
        ),
        FormCount(
          qaKey: NestsKeys.formDroneFlights,
          warning: fieldWarnings['drone_flights'],
          helpId: 'drone_flights',
          label: f.drone_flights,
          value: draft.droneFlights,
          onChanged: (v) => update(() => draft.droneFlights = v),
        ),
        FormCount(
          qaKey: NestsKeys.formEggsCount,
          warning: fieldWarnings['eggs_count'],
          label: f.eggs_count,
          value: draft.eggsCount,
          onChanged: (v) => update(() => draft.eggsCount = v),
        ),
        FormChoice<String>(
          qaKey: NestsKeys.formLayingCode,
          label: f.laying_code,
          value: draft.layingCode,
          tiles: true,
          helpId: 'laying_code',
          choices: _listChoices(
            'laying_code',
            codes.layingCodes,
            layingCodeLabel,
            noneLabel: f.laying_none,
            caption: true,
          ),
          onChanged: (v) => update(() => draft.layingCode = v),
        ),
        FormCount(
          qaKey: NestsKeys.formEggsUnhatched,
          helpId: 'eggs_unhatched',
          label: f.eggs_unhatched,
          value: draft.eggsUnhatched,
          onChanged: (v) => update(() => draft.eggsUnhatched = v),
        ),
      ],
      'chicks': [
        FormCount(
          qaKey: NestsKeys.formChicksMax,
          warning: fieldWarnings['chicks_max'],
          label: f.chicks_max,
          value: draft.chicksMax,
          onChanged: (v) => update(() => draft.chicksMax = v),
        ),
        FormCount(
          qaKey: NestsKeys.formChicksDeadInNest,
          label: f.chicks_dead_in_nest,
          value: draft.chicksDeadInNest,
          onChanged: (v) => update(() => draft.chicksDeadInNest = v),
        ),
        FormCount(
          qaKey: NestsKeys.formChicksMissing,
          label: f.chicks_missing,
          value: draft.chicksMissing,
          onChanged: (v) => update(() => draft.chicksMissing = v),
        ),
        FormCount(
          qaKey: NestsKeys.formChicksRinged,
          warning: fieldWarnings['chicks_ringed'],
          label: f.chicks_ringed,
          helpId: 'chicks_ringed',
          value: draft.chicksRinged,
          onChanged: (v) => update(() => draft.chicksRinged = v),
        ),
        FormCount(
          qaKey: NestsKeys.formFledgedBeforeHarvest,
          warning: fieldWarnings['fledged_before_harvest'],
          helpId: 'fledged_before_harvest',
          label: f.fledged_before_harvest,
          value: draft.fledgedBeforeHarvest,
          onChanged: (v) => update(() => draft.fledgedBeforeHarvest = v),
        ),
        FormCount(
          qaKey: NestsKeys.formFledgedAfterHarvest,
          helpId: 'fledged_after_harvest',
          label: f.fledged_after_harvest,
          value: draft.fledgedAfterHarvest,
          onChanged: (v) => update(() => draft.fledgedAfterHarvest = v),
        ),
        QaId(
          NestsKeys.formFledgedTotal,
          child: Text(
            f.fledged_total(total: '${draft.fledgedTotal ?? 0}'),
            style: sb.text.titleSmall,
          ),
        ),
        FormCount(
          qaKey: NestsKeys.formFledgedRinged,
          helpId: 'fledged_ringed',
          label: f.fledged_ringed,
          value: draft.fledgedRinged,
          onChanged: (v) => update(() => draft.fledgedRinged = v),
        ),
        FormCount(
          qaKey: NestsKeys.formDeadAfterFledging,
          label: f.dead_after_fledging,
          value: draft.deadAfterFledging,
          onChanged: (v) => update(() => draft.deadAfterFledging = v),
        ),
        FormText(
          qaKey: NestsKeys.formFailureCause,
          helpId: 'failure_cause',
          label: f.failure_cause,
          value: draft.failureCause,
          onChanged: (v) => update(() => draft.failureCause = v),
        ),
      ],
      'protection': [
        FormPick<String>(
          qaKey: NestsKeys.formProtectionMethod,
          label: f.protection_method,
          value: draft.protectionMethod,
          helpId: 'protection_method',
          options: _listOptions(
            'protection_method',
            codes.protectionMethods,
            protectionMethodLabel,
          ),
          onChanged: (v) => update(() => draft.protectionMethod = v),
        ),
        FormSwitch(
          qaKey: NestsKeys.formStakes,
          label: f.stakes,
          value: draft.stakes,
          helpId: 'stakes',
          onChanged: (v) => update(() => draft.stakes = v),
        ),
        FormDate(
          qaKey: NestsKeys.formProtectionInstalledOn,
          helpId: 'protection_installed_on',
          label: f.protection_installed_on,
          value: draft.protectionInstalledOn,
          onChanged: (v) => update(() => draft.protectionInstalledOn = v),
        ),
        FormDate(
          qaKey: NestsKeys.formProtectionRemovedOn,
          helpId: 'protection_removed_on',
          label: f.protection_removed_on,
          value: draft.protectionRemovedOn,
          onChanged: (v) => update(() => draft.protectionRemovedOn = v),
        ),
        Row(
          children: [
            Expanded(child: Text(f.moves, style: sb.text.titleSmall)),
            const FieldHelpButton(qaKey: NestsKeys.formMovesGroup, fieldId: 'moves'),
          ],
        ),
        const FieldHelpText(fieldId: 'moves'),
        for (var i = 0; i < draft.moves.length; i++) moveRow(i),
        Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SbButton(
              qaKey: NestsKeys.formMoveAdd,
              label: f.move_add,
              kind: SbButtonKind.outline,
              leading: const Icon(Icons.add_rounded),
              onPressed: draft.moves.length >= 6
                  ? null
                  : () => update(() {
                        draft.moves.add('');
                        _moveIds.add(_nextMoveId++);
                      }),
            ),
            QaId(
              NestsKeys.formMovesTotal,
              child: Text(
                f.moves_total(total: '${draft.movesTotal}'),
                style: sb.text.titleSmall,
              ),
            ),
          ],
        ),
      ],
      'adults': [
        adult(
          heading: f.male,
          identityKey: NestsKeys.formMaleIdentity,
          identity: draft.maleIdentity,
          onIdentity: (v) => update(() => draft.maleIdentity = v),
          tagKey: NestsKeys.formMaleTagCode,
          tag: draft.maleTagCode,
          onTag: (v) => update(() => draft.maleTagCode = v),
          ringKey: NestsKeys.formMaleRing,
          ring: draft.maleRing,
          onRing: (v) => update(() => draft.maleRing = v),
          melanisticKey: NestsKeys.formMaleMelanistic,
          melanistic: draft.maleMelanistic,
          onMelanistic: (v) => update(() => draft.maleMelanistic = v),
        ),
        adult(
          heading: f.female,
          identityKey: NestsKeys.formFemaleIdentity,
          identity: draft.femaleIdentity,
          onIdentity: (v) => update(() => draft.femaleIdentity = v),
          tagKey: NestsKeys.formFemaleTagCode,
          tag: draft.femaleTagCode,
          onTag: (v) => update(() => draft.femaleTagCode = v),
          ringKey: NestsKeys.formFemaleRing,
          ring: draft.femaleRing,
          onRing: (v) => update(() => draft.femaleRing = v),
          melanisticKey: NestsKeys.formFemaleMelanistic,
          melanistic: draft.femaleMelanistic,
          onMelanistic: (v) => update(() => draft.femaleMelanistic = v),
        ),
      ],
      'farmer': [
        FormChoice<String>(
          qaKey: NestsKeys.formFarmerAgreement,
          label: f.farmer_agreement,
          value: draft.farmerAgreement,
          choices: _choices(codes.farmerAgreements, farmerAgreementLabel),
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
          helper: t.nests.form_ui.farmer_privacy,
          onChanged: (v) => update(() => draft.farmerContact = v),
        ),
      ],
      'remarks': [
        FormText(
          qaKey: NestsKeys.formRemarks,
          label: f.remarks,
          value: draft.remarks,
          maxLines: 4,
          onChanged: (v) => update(() => draft.remarks = v),
        ),
      ],
    };

    return Scaffold(
      appBar: _bar(title),
      body: QaId(
        NestsKeys.formScreen,
        child: Column(
          children: [
            NestJumpBar(active: _active, onJump: _jump),
            Expanded(
              child: ListView(
                key: _listKey,
                controller: _scroll,
                scrollCacheExtent: const ScrollCacheExtent.pixels(100000),
                padding: EdgeInsets.fromLTRB(sb.margin, 0, sb.margin, 32),
                children: [
                  for (final s in nestFormSections)
                    FormSection(
                      sectionKey: _sectionKeys[s]!,
                      title: nestFormSectionTitle(s),
                      children: sections[s]!,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (warnings.isNotEmpty)
            SbNotice(
              kind: SbNoticeKind.warning,
              qaKey: NestsKeys.formWarning,
              message: t.nests.form.warning(items: warnings.join(', ')),
            ),
          SbStickyActionBar(
            reason: errors.isEmpty ? null : errors.join('\n'),
            reasonQaKey: NestsKeys.formValidationError,
            primary: SbButton(
              qaKey: NestsKeys.formSave,
              label: t.common.save,
              expanded: true,
              leading: const Icon(Icons.check_rounded),
              loading: _saving,
              onPressed: canSave ? () => _save(draft) : null,
            ),
          ),
        ],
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
    final sb = context.sb;
    final Widget map;
    if (draft.hasLocation) {
      map = SbMiniMap(
        kind: SbMiniMapKind.coordinates,
        qaKey: NestsKeys.formLocation,
        coordinates: t.nests.form.location_value(
          lat: draft.lat!.toStringAsFixed(5),
          lon: draft.lon!.toStringAsFixed(5),
        ),
        semanticLabel: t.nests.form_ui.location_semantics,
      );
    } else if (locating) {
      map = const SbMiniMap(kind: SbMiniMapKind.loading);
    } else {
      map = SbMiniMap(
        kind: SbMiniMapKind.unavailable,
        qaKey: NestsKeys.formGpsDenied,
        message: t.nests.form.gps_denied,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SbGroupHeader(label: t.nests.fields.location),
        const SizedBox(height: 4),
        map,
        if (locating && !draft.hasLocation)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              t.nests.form.gps_locating,
              style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SbButton(
              qaKey: NestsKeys.formLocationPick,
              label: t.nests.form.pick,
              kind: SbButtonKind.outline,
              leading: const Icon(Icons.edit_location_alt_rounded),
              onPressed: onPick,
            ),
            SbButton(
              qaKey: NestsKeys.formLocationGps,
              label: t.nests.form.retry_gps,
              kind: SbButtonKind.text,
              leading: const Icon(Icons.my_location_rounded),
              onPressed: locating ? null : onGps,
            ),
          ],
        ),
      ],
    );
  }
}
