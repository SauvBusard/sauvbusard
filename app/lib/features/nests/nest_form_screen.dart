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
import '../../core/reference/territory.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../capture/location_picker_screen.dart';
import '../glossary/field_help.dart';
import '../glossary/glossary_data.dart';
import 'form_widgets.dart';
import 'nest_form_drafts.dart';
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

const _primarySpecies = ['pygargus', 'cyaneus', 'aeruginosus', 'unknown'];
const _moreSpecies = ['macrourus', 'maillardi'];
const _entryStatuses = ['suspected', 'located', 'marked', 'protected'];

List<String> _byFrequency(List<String> values, Map<String, int> counts) {
  final top = [
    for (final v in values)
      if ((counts[v] ?? 0) > 0) v,
  ]..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  final head = top.take(6).toList();
  return [...head, for (final v in values) if (!head.contains(v)) v];
}

class _FieldNote extends StatelessWidget {
  const _FieldNote({required this.text, this.qaKey, this.warning = false});

  final String text;
  final String? qaKey;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final sb = context.sb;
    final Widget body = warning
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, size: 16, color: sb.colors.warning),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  text,
                  style: sb.text.bodySmall.copyWith(color: sb.colors.ink),
                ),
              ),
            ],
          )
        : Text(text, style: sb.text.caption.copyWith(color: sb.colors.inkMuted));
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: sbQa(qaKey, body),
    );
  }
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
  var _resumed = false;
  var _seasonFocused = false;
  double? _accuracyM;
  String? _onlineError;
  List<({String? code, int year})> _mine = const [];
  List<String> _habitatOrder = codes.habitats;
  List<String> _protectionOrder = codes.protectionMethods;
  late final NestFormDrafts _drafts;

  bool get _isEdit => widget.editId != null;

  bool get _guardEdit => _isEdit && (_draft?.isDirty ?? false);

  @override
  void initState() {
    super.initState();
    _drafts = ref.read(nestFormDraftsProvider.notifier);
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

  Duration get _scrollDuration => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : const Duration(milliseconds: 250);

  Future<void> _jump(String section) async {
    final target = _sectionKeys[section]?.currentContext;
    if (target == null) return;
    setState(() {
      _active = section;
      _jumping = true;
    });
    await Scrollable.ensureVisible(
      target,
      duration: _scrollDuration,
      curve: Curves.easeOutCubic,
    );
    if (mounted) setState(() => _jumping = false);
  }

  Future<void> _scrollToKey(String key) async {
    final root = _listKey.currentContext;
    if (root == null) return;
    Element? hit;
    void visit(Element e) {
      if (hit != null) return;
      if (e.widget.key == ValueKey<String>(key)) {
        hit = e;
        return;
      }
      e.visitChildren(visit);
    }

    root.visitChildElements(visit);
    final target = hit;
    if (target == null || !target.mounted) return;
    await Scrollable.ensureVisible(
      target,
      duration: _scrollDuration,
      curve: Curves.easeOutCubic,
      alignment: 0.15,
    );
  }

  Future<void> _loadStats() async {
    final me = ref.read(currentUserProvider);
    final db = ref.read(appDatabaseProvider);
    final rows =
        await (db.select(db.nests)..where((n) => n.deletedAt.isNull())).get();
    final habitats = <String, int>{};
    final methods = <String, int>{};
    for (final r in rows) {
      final h = r.habitat;
      if (h != null) habitats[h] = (habitats[h] ?? 0) + 1;
      methods[r.protectionMethod] = (methods[r.protectionMethod] ?? 0) + 1;
    }
    _mine = [
      for (final r in rows)
        if (me != null && r.authorId == me.id)
          (code: r.localCode, year: r.seasonYear),
    ];
    _habitatOrder = _byFrequency(codes.habitats, habitats);
    _protectionOrder = _byFrequency(codes.protectionMethods, methods);
  }

  Future<void> _init() async {
    final editId = widget.editId;
    if (editId != null) {
      final row = await ref.read(nestsDaoProvider).nestById(editId);
      if (row == null || !mounted) return;
      final draft = NestDraft.fromRecord(NestRecord.fromRow(row))..markBaseline();
      await _loadStats();
      if (!mounted) return;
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
    await _loadStats();
    if (!mounted) return;
    final stored = _drafts.read<NestDraft>(newNestDraftKey());
    if (stored != null && stored.isDirty) {
      _resume(stored);
      return;
    }
    await _startFresh();
  }

  void _resume(NestDraft draft) {
    setState(() {
      _draft = draft;
      _createdAt = ref.read(clockProvider).now();
      _resumed = true;
      _moveIds
        ..clear()
        ..addAll([for (final _ in draft.moves) _nextMoveId++]);
      _runAutofill();
    });
  }

  Future<void> _startFresh() async {
    final now = ref.read(clockProvider).now();
    final prefill = widget.prefill;
    final draft = NestDraft(
      id: const Uuid().v7(),
      seasonYear: prefill?.foundOn?.year ?? now.year,
    )..nestFoundOn = SbFormat.isoDate(now);
    if (prefill != null) {
      final species = prefill.species;
      if (species != null && species != 'unknown') {
        draft
          ..species = species
          ..choose('species');
      }
      if (prefill.lat != null && prefill.lon != null) {
        draft
          ..lat = prefill.lat
          ..lon = prefill.lon;
      }
      final foundOn = prefill.foundOn;
      if (foundOn != null) {
        draft
          ..nestFoundOn = SbFormat.isoDate(foundOn)
          ..choose('nest_found_on');
      }
    }
    setState(() {
      _draft = draft;
      _createdAt = now;
      _moveIds.clear();
      _resumed = false;
      if (draft.hasLocation) {
        _pendingFill = true;
        _runAutofill();
      }
      draft.markBaseline();
    });
    _drafts.keep(newNestDraftKey(), draft);
    if (!draft.hasLocation) await _locate(initial: true);
  }

  void _runAutofill({bool force = false}) {
    final draft = _draft;
    final g = ref.read(gazetteerProvider).value;
    if (draft == null || !draft.hasLocation || g == null) return;
    final clean = !_isEdit && !draft.isDirty;
    final found = g.lookup(draft.lat!, draft.lon!);
    if (_pendingFill || force) {
      _places.apply(draft, found, force: force, localCode: _localCode(draft));
    } else {
      _places.observe(found);
    }
    if (clean) draft.markBaseline();
    _pendingFill = false;
    _onlineError = null;
  }

  String Function(String)? _localCode(NestDraft draft) => !_isEdit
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

  void _undoToast(String message, VoidCallback undo) {
    SbToast.show(
      context,
      message: message,
      actionLabel: t.nests.detail.undo,
      qaKey: NestsKeys.formToast,
      actionQaKey: NestsKeys.formToastUndo,
      onAction: () {
        if (mounted) setState(undo);
      },
    );
  }

  Future<void> _locate({bool initial = false}) async {
    final draft = _draft;
    if (draft == null) return;
    setState(() => _locating = true);
    final service = ref.read(locationServiceProvider);
    GeoFix? fix;
    if (await service.ensurePermission() == LocationPermissionState.granted) {
      fix = await service.current();
    }
    if (!mounted) return;
    setState(() => _locating = false);
    if (fix == null) return;
    final lat = double.parse(fix.lat.toStringAsFixed(5));
    final lon = double.parse(fix.lon.toStringAsFixed(5));
    final before = draft.hasLocation ? (lat: draft.lat!, lon: draft.lon!) : null;
    if (_isEdit && before != null) {
      final meters = const Distance().as(
        LengthUnit.Meter,
        LatLng(before.lat, before.lon),
        LatLng(lat, lon),
      );
      final ok = await showSbConfirm(
        context: context,
        title: t.nests.form.gps_replace_title,
        message: t.nests.form.gps_replace_message(
          distance: distanceLabel(meters.round()),
        ),
        confirmLabel: t.nests.form.gps_replace,
        cancelLabel: t.common.cancel,
        confirmQaKey: NestsKeys.formGpsReplaceConfirm,
        cancelQaKey: NestsKeys.formGpsReplaceKeep,
      );
      if (!ok || !mounted) return;
    }
    final clean = initial && !draft.isDirty;
    setState(() {
      _accuracyM = fix!.accuracyM;
      draft
        ..lat = lat
        ..lon = lon;
      _positionChanged();
      if (clean) draft.markBaseline();
    });
    if (before != null) {
      _undoToast(t.nests.form.gps_replaced, () {
        draft
          ..lat = before.lat
          ..lon = before.lon;
        _accuracyM = null;
        _positionChanged();
      });
    }
  }

  Future<void> _pick(NestDraft draft) async {
    final start = draft.hasLocation ? LatLng(draft.lat!, draft.lon!) : null;
    final picked = await context.push<LatLng>(
      '/location-picker',
      extra: LocationPickerArgs(initial: start),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _accuracyM = null;
      draft
        ..lat = double.parse(picked.latitude.toStringAsFixed(5))
        ..lon = double.parse(picked.longitude.toStringAsFixed(5));
      _positionChanged();
    });
  }

  void _fillFromPosition(NestDraft draft) {
    final before = (
      insee: draft.communeInsee,
      lieuDit: draft.lieuDit,
      code: draft.localCode,
    );
    setState(() => _runAutofill(force: true));
    _undoToast(t.nests.form.place_filled, () {
      draft
        ..communeInsee = before.insee
        ..lieuDit = before.lieuDit
        ..localCode = before.code;
      _places
        ..markEdited(PlaceField.commune)
        ..markEdited(PlaceField.lieuDit)
        ..markEdited(PlaceField.localCode);
    });
  }

  void _removeMove(NestDraft draft, int i) {
    final value = draft.moves[i];
    final id = _moveIds[i];
    setState(() {
      draft.moves.removeAt(i);
      _moveIds.removeAt(i);
    });
    _undoToast(t.nests.form.move_removed, () {
      draft.moves.insert(i, value);
      _moveIds.insert(i, id);
    });
  }

  Future<void> _save(NestDraft draft) async {
    if (_saving || draft.errors().isNotEmpty) return;
    setState(() => _saving = true);
    final now = ref.read(clockProvider).now().toUtc();
    final me = ref.read(currentUserProvider);
    final isEdit = _isEdit;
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
    if (!isEdit) _drafts.drop(newNestDraftKey());
    SbToast.show(
      context,
      message: t.nests.form.saved,
      qaKey: NestsKeys.formSaved,
    );
    context.go('/nests/${draft.id}');
  }

  Future<bool> _confirmDiscard({required bool edit}) => showSbConfirm(
        context: context,
        title: edit
            ? t.nests.draft.discard_edit_title
            : t.nests.draft.discard_nest_title,
        message: edit
            ? t.nests.draft.discard_edit_message
            : t.nests.draft.discard_message,
        confirmLabel: t.nests.draft.discard,
        cancelLabel: t.nests.draft.keep,
        destructive: true,
        confirmQaKey: NestsKeys.draftDiscardConfirm,
        cancelQaKey: NestsKeys.draftKeep,
      );

  Future<void> _abandon() async {
    if (!await _confirmDiscard(edit: false) || !mounted) return;
    _drafts.drop(newNestDraftKey());
    setState(() {
      _resumed = false;
      _draft = null;
    });
    await _startFresh();
  }

  void _release() {
    final draft = _draft;
    if (_isEdit || draft == null || draft.isDirty) return;
    _drafts.drop(newNestDraftKey());
  }

  Future<void> _close() async {
    if (_guardEdit && !await _confirmDiscard(edit: true)) return;
    if (!mounted) return;
    _release();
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
    final isEdit = _isEdit;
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
    final issues = draft.issues();
    final shownIssues = [
      for (final i in issues)
        if (!(i.key == NestsKeys.formSeasonYear && _seasonFocused)) i,
    ];
    final problem = {for (final i in shownIssues.reversed) i.key: i.message};
    final warnings = draft.warnings();
    final fieldWarnings = {
      for (final e in draft.fieldWarnings().entries)
        e.key: t.nests.form.warning(items: e.value),
    };
    void update(VoidCallback change) => setState(change);
    void choose(String field, VoidCallback change) => setState(() {
          draft.choose(field);
          change();
        });
    final canSave = issues.isEmpty && !_saving;
    final gazetteer = ref.watch(gazetteerProvider).value;
    final found = _places.place;
    final insee = draft.communeInsee.trim().toUpperCase();
    final commune = gazetteer?.byInsee(insee) ??
        (found?.commune.insee == insee ? found?.commune : null);
    final lieuDitDistance = found?.lieuDit?.distanceM;

    Widget dateField(
      String key,
      String label,
      String? value,
      ValueChanged<String?> onChanged, {
      String? helpId,
      String? choiceField,
    }) {
      final warning = fieldWarnings[key];
      final defaulted =
          choiceField != null && draft.isDefault(choiceField) && value != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormDate(
            qaKey: key,
            label: label,
            helpId: helpId,
            value: value,
            onChanged: (v) {
              if (choiceField != null) draft.choose(choiceField);
              onChanged(v);
            },
          ),
          if (defaulted) _FieldNote(text: t.capture.default_value),
          if (warning != null)
            _FieldNote(text: warning, qaKey: '$key.warning', warning: true),
        ],
      );
    }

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
                errorText: problem[NestsKeys.formMove(i)],
                onChanged: (v) => update(() => draft.moves[i] = v),
              ),
            ),
            const SizedBox(width: 4),
            sbQa(
              NestsKeys.formMoveRemove(i),
              SbPressable(
                radius: 24,
                semanticLabel: f.move_remove_n(
                  n: '${i + 1}',
                  value: draft.moves[i].trim().isEmpty
                      ? t.places.empty_value
                      : '${draft.moves[i].trim()}\u00a0m',
                ),
                excludeChildSemantics: true,
                onTap: () => _removeMove(draft, i),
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
      required String identityField,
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
              isDefault: draft.isDefault(identityField),
              helpId: 'adult_identity',
              choices: _listChoices('adult_identity', codes.adultIdentities, adultIdentityLabel),
              onChanged: (v) => choose(identityField, () => onIdentity(v)),
            ),
            if (identity == 'tagged_read' || tag.isNotEmpty) ...[
              const SizedBox(height: 16),
              FormText(
                qaKey: tagKey,
                upperCase: true,
                label: f.tag_code,
                value: tag,
                mono: true,
                helpId: 'tag_code',
                errorText: problem[tagKey],
                onChanged: onTag,
              ),
            ],
            if (identity == 'ringed' || ring.isNotEmpty) ...[
              const SizedBox(height: 16),
              FormText(
                qaKey: ringKey,
                upperCase: true,
                label: f.ring,
                value: ring,
                mono: true,
                errorText: problem[ringKey],
                onChanged: onRing,
              ),
            ],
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

    SbChoice<String> speciesChoice(String code) => SbChoice<String>(
          value: code,
          code: code,
          label: t.capture.species_short[code] ?? code,
          short: codes.speciesAbbr[code],
          semanticLabel: speciesLabel(code),
          icon: sbSpeciesIcon(code),
          iconColor: sb.speciesColor(code),
        );

    final statusChoices = [
      for (final v in _entryStatuses)
        SbChoice(value: v, label: nestStatusLabel(v), code: v),
    ];
    final statusMore = [
      for (final v in codes.nestStatuses)
        if (!_entryStatuses.contains(v))
          SbChoice(value: v, label: nestStatusLabel(v), code: v),
    ];

    final sections = <String, List<Widget>>{
      'essential': [
        if (!isEdit)
          sbQa(
            NestsKeys.formRequiredHint,
            Text(
              t.nests.form.required_hint,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
          ),
        FormChoice<String>(
          qaKey: NestsKeys.formSpecies,
          label: f.species,
          value: draft.species,
          tiles: true,
          perRow: 2,
          isDefault: draft.isDefault('species'),
          moreLabel: t.capture.species_more,
          moreQaKey: NestsKeys.formSpeciesMore,
          choices: [for (final c in _primarySpecies) speciesChoice(c)],
          moreChoices: [for (final c in _moreSpecies) speciesChoice(c)],
          onChanged: (v) => choose('species', () => draft.species = v),
        ),
        _LocationBlock(
          draft: draft,
          locating: _locating,
          accuracyM: _accuracyM,
          isEdit: isEdit,
          error: problem[NestsKeys.formLocationPick],
          onPick: () => _pick(draft),
          onGps: _locate,
        ),
        PlaceBlock(
          draft: draft,
          autofill: _places,
          ready: gazetteer != null,
          searching: _searching,
          onlineError: _onlineError,
          onFill: () => _fillFromPosition(draft),
          onOnline: () => _online(draft),
          territoryLabel: ref.watch(territoryProvider).label,
          communeLabel: commune?.label,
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
          errorText: problem[NestsKeys.formLieuDit],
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
            _habitatOrder,
            habitatLabel,
            noneLabel: f.habitat_none,
          ),
          onChanged: (v) => update(() => draft.habitat = v),
        ),
        FormCount(
          qaKey: NestsKeys.formEggsCount,
          warning: fieldWarnings[NestsKeys.formEggsCount],
          label: f.eggs_count,
          value: draft.eggsCount,
          onChanged: (v) => update(() => draft.eggsCount = v),
        ),
        FormCount(
          qaKey: NestsKeys.formChicksMax,
          warning: fieldWarnings[NestsKeys.formChicksMax],
          label: f.chicks_max,
          value: draft.chicksMax,
          onChanged: (v) => update(() => draft.chicksMax = v),
        ),
        FormPick<String>(
          qaKey: NestsKeys.formProtectionMethod,
          label: f.protection_method,
          value: draft.protectionMethod,
          isDefault: draft.isDefault('protection_method'),
          helpId: 'protection_method',
          options: _listOptions(
            'protection_method',
            _protectionOrder,
            protectionMethodLabel,
          ),
          onChanged: (v) => choose('protection_method', () => draft.protectionMethod = v),
        ),
        if (isEdit) ...[
          FormPick<String>(
            qaKey: NestsKeys.formStatus,
            label: f.status,
            value: draft.status,
            enabled: false,
            helpId: 'status',
            options: _options(codes.nestStatuses, nestStatusLabel),
            onChanged: (v) => update(() => draft.status = v),
          ),
          Text(
            t.nests.form.status_locked,
            style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
          ),
        ] else
          FormChoice<String>(
            qaKey: NestsKeys.formStatus,
            label: f.status,
            value: draft.status,
            tiles: true,
            perRow: 2,
            isDefault: draft.isDefault('status'),
            helpId: 'status',
            moreLabel: t.nests.form.status_more,
            moreQaKey: NestsKeys.formStatusMore,
            choices: statusChoices,
            moreChoices: statusMore,
            onChanged: (v) => choose('status', () => draft.status = v),
          ),
      ],
      'sheet': [
        FormChoice<String>(
          qaKey: NestsKeys.formSheetType,
          label: f.sheet_type,
          value: draft.resolvedSheetType,
          tiles: true,
          isDefault: draft.isDefault('sheet_type'),
          helpId: 'sheet_type',
          choices: _listChoices(
            'sheet_type',
            codes.sheetTypes,
            sheetTypeLabel,
            caption: true,
          ),
          onChanged: (v) => choose('sheet_type', () => draft.sheetType = v),
        ),
        FormChoice<String>(
          qaKey: NestsKeys.formNestType,
          label: f.nest_type,
          value: draft.nestType,
          perRow: 2,
          tiles: true,
          isDefault: draft.isDefault('nest_type'),
          helpId: 'nest_type',
          choices: _listChoices(
            'nest_type',
            codes.nestTypes,
            nestTypeLabel,
            caption: true,
          ),
          onChanged: (v) => choose('nest_type', () => draft.nestType = v),
        ),
        Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onFocusChange: (focused) => setState(() => _seasonFocused = focused),
          child: FormText(
            qaKey: NestsKeys.formSeasonYear,
            label: f.season_year,
            value: draft.seasonText,
            number: true,
            errorText: problem[NestsKeys.formSeasonYear],
            onChanged: (v) => update(() {
              draft.seasonText = v;
              if (draft.seasonValid) {
                _places.refreshLocalCode(draft, _localCode(draft));
              }
            }),
          ),
        ),
        FormText(
          qaKey: NestsKeys.formLocalCode,
          label: f.local_code,
          value: draft.localCode,
          mono: true,
          helpId: 'local_code',
          errorText: problem[NestsKeys.formLocalCode],
          helper: _places.isAuto(PlaceField.localCode, draft.localCode)
              ? t.places.local_code_auto
              : null,
          onChanged: (v) => update(() => draft.localCode = v),
        ),
      ],
      'dates': [
        dateField(
          NestsKeys.formPairFoundOn,
          f.pair_found_on,
          draft.pairFoundOn,
          (v) => update(() => draft.pairFoundOn = v),
        ),
        dateField(
          NestsKeys.formNestFoundOn,
          f.nest_found_on,
          draft.nestFoundOn,
          (v) => update(() => draft.nestFoundOn = v),
          choiceField: 'nest_found_on',
        ),
        dateField(
          NestsKeys.formFirstVisitOn,
          f.first_visit_on,
          draft.firstVisitOn,
          (v) => update(() => draft.firstVisitOn = v),
        ),
        dateField(
          NestsKeys.formLayingEstimatedOn,
          f.laying_estimated_on,
          draft.layingEstimatedOn,
          (v) => update(() => draft.layingEstimatedOn = v),
        ),
        dateField(
          NestsKeys.formFledgingOn,
          f.fledging_on,
          draft.fledgingOn,
          (v) => update(() => draft.fledgingOn = v),
        ),
        dateField(
          NestsKeys.formHarvestOn,
          f.harvest_on,
          draft.harvestOn,
          (v) => update(() => draft.harvestOn = v),
          helpId: 'harvest_on',
        ),
        if (draft.harvestOn != null)
          FormChoice<String>(
            qaKey: NestsKeys.formHarvestPrecision,
            label: f.harvest_precision,
            value: draft.harvestPrecision,
            perRow: 1,
            isDefault: draft.isDefault('harvest_precision'),
            helpId: 'harvest_precision',
            choices: _listChoices('date_precision', codes.datePrecisions, datePrecisionLabel),
            onChanged: (v) => choose('harvest_precision', () => draft.harvestPrecision = v),
          ),
        FormText(
          qaKey: NestsKeys.formBroodStage,
          label: f.brood_stage,
          value: draft.broodStage,
          helpId: 'brood_stage',
          errorText: problem[NestsKeys.formBroodStage],
          onChanged: (v) => update(() => draft.broodStage = v),
        ),
      ],
      'laying': [
        FormSwitch(
          qaKey: NestsKeys.formDroneUsed,
          helpId: 'drone_used',
          label: f.drone_used,
          value: draft.droneUsed,
          onChanged: (v) => update(() {
            draft.droneUsed = v;
            if (!v) draft.droneFlights = '0';
          }),
        ),
        if (draft.droneUsed)
          FormCount(
            qaKey: NestsKeys.formDroneFlights,
            warning: fieldWarnings[NestsKeys.formDroneFlights],
            helpId: 'drone_flights',
            label: f.drone_flights,
            value: draft.droneFlights,
            onChanged: (v) => update(() => draft.droneFlights = v),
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
          warning: fieldWarnings[NestsKeys.formChicksRinged],
          label: f.chicks_ringed,
          helpId: 'chicks_ringed',
          value: draft.chicksRinged,
          onChanged: (v) => update(() => draft.chicksRinged = v),
        ),
        FormCount(
          qaKey: NestsKeys.formFledgedBeforeHarvest,
          warning: fieldWarnings[NestsKeys.formFledgedBeforeHarvest],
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
          errorText: problem[NestsKeys.formFailureCause],
          onChanged: (v) => update(() => draft.failureCause = v),
        ),
      ],
      'protection': [
        FormSwitch(
          qaKey: NestsKeys.formStakes,
          label: f.stakes,
          value: draft.stakes,
          helpId: 'stakes',
          onChanged: (v) => update(() => draft.stakes = v),
        ),
        dateField(
          NestsKeys.formProtectionInstalledOn,
          f.protection_installed_on,
          draft.protectionInstalledOn,
          (v) => update(() => draft.protectionInstalledOn = v),
          helpId: 'protection_installed_on',
        ),
        dateField(
          NestsKeys.formProtectionRemovedOn,
          f.protection_removed_on,
          draft.protectionRemovedOn,
          (v) => update(() => draft.protectionRemovedOn = v),
          helpId: 'protection_removed_on',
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
        if (fieldWarnings[NestsKeys.formMovesTotal] != null)
          _FieldNote(
            text: fieldWarnings[NestsKeys.formMovesTotal]!,
            qaKey: '${NestsKeys.formMovesTotal}.warning',
            warning: true,
          ),
      ],
      'adults': [
        adult(
          heading: f.male,
          identityField: 'male_identity',
          identityKey: NestsKeys.formMaleIdentity,
          identity: draft.maleIdentity,
          onIdentity: (v) => draft.maleIdentity = v,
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
          identityField: 'female_identity',
          identityKey: NestsKeys.formFemaleIdentity,
          identity: draft.femaleIdentity,
          onIdentity: (v) => draft.femaleIdentity = v,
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
          isDefault: draft.isDefault('farmer_agreement'),
          choices: _choices(codes.farmerAgreements, farmerAgreementLabel),
          onChanged: (v) => choose('farmer_agreement', () => draft.farmerAgreement = v),
        ),
        dateField(
          NestsKeys.formFarmerContactedOn,
          f.farmer_contacted_on,
          draft.farmerContactedOn,
          (v) => update(() => draft.farmerContactedOn = v),
        ),
        FormText(
          qaKey: NestsKeys.formFarmerContact,
          label: f.farmer_contact,
          value: draft.farmerContact,
          errorText: problem[NestsKeys.formFarmerContact],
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
          errorText: problem[NestsKeys.formRemarks],
          onChanged: (v) => update(() => draft.remarks = v),
        ),
      ],
    };

    final reason = shownIssues.isEmpty
        ? null
        : shownIssues.length == 1
            ? shownIssues.first.message
            : t.nests.form.errors_more(
                first: shownIssues.first.message,
                n: '${shownIssues.length - 1}',
              );
    final firstWarningKey = draft.fieldWarnings().keys.firstOrNull;

    return PopScope(
      canPop: !_guardEdit,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _release();
        } else {
          _close();
        }
      },
      child: Scaffold(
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
                    if (_resumed) ...[
                      const SizedBox(height: 12),
                      SbNotice(
                        message: t.nests.draft.resumed_nest,
                        icon: Icons.edit_note_rounded,
                        qaKey: NestsKeys.draftNotice,
                        action: SbNoticeAction(
                          label: t.nests.draft.discard,
                          qaKey: NestsKeys.draftDiscard,
                          onTap: _abandon,
                        ),
                      ),
                    ],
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
                message: warnings.length == 1
                    ? t.nests.form.warning_one
                    : t.nests.form.warning_other(n: '${warnings.length}'),
                action: firstWarningKey == null
                    ? null
                    : SbNoticeAction(
                        label: t.nests.form.warning_see,
                        onTap: () => _scrollToKey(firstWarningKey),
                      ),
              ),
            SbStickyActionBar(
              reason: reason,
              reasonQaKey: NestsKeys.formValidationError,
              onReasonTap: shownIssues.isEmpty
                  ? null
                  : () => _scrollToKey(shownIssues.first.key),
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
      ),
    );
  }
}

class _LocationBlock extends StatelessWidget {
  const _LocationBlock({
    required this.draft,
    required this.locating,
    required this.accuracyM,
    required this.isEdit,
    required this.error,
    required this.onPick,
    required this.onGps,
  });

  final double? accuracyM;
  final bool isEdit;
  final String? error;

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
        if (draft.hasLocation && accuracyM != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: sbQa(
              NestsKeys.formGpsAccuracy,
              Text(
                t.nests.form.gps_accuracy(m: '${accuracyM!.round()}'),
                style: sb.text.caption.copyWith(color: sb.colors.inkMuted),
              ),
            ),
          ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              error!,
              style: sb.text.bodySmall.copyWith(color: sb.colors.danger),
            ),
          ),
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
