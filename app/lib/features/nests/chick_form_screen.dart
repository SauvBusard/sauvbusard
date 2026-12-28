import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/reference/chick_age.dart';
import '../../core/reference/codes.dart' as codes;
import '../../core/reference/labels.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../capture/widgets.dart' show UpperCaseTextField;
import 'chick_age_gauge.dart';
import 'form_widgets.dart';
import 'nest_form_drafts.dart';
import 'nest_rules.dart';
import 'nests_keys.dart';

class ChickDraft {
  const ChickDraft({
    required this.ring,
    required this.weight,
    required this.sex,
    required this.wing,
    required this.ringedOn,
    required this.sexTouched,
    required this.dateTouched,
  });

  final String ring;
  final String weight;
  final String sex;
  final String wing;
  final String? ringedOn;
  final bool sexTouched;
  final bool dateTouched;

  bool get isBlank =>
      ring.isEmpty &&
      weight.isEmpty &&
      wing.isEmpty &&
      !sexTouched &&
      !dateTouched;

  bool sameValues(ChickDraft other) =>
      ring == other.ring &&
      weight == other.weight &&
      sex == other.sex &&
      wing == other.wing &&
      ringedOn == other.ringedOn;
}

String? nextRing(String ring) {
  final match = RegExp(r'^(.*?)(\d+)$').firstMatch(ring);
  if (match == null) return null;
  final digits = match.group(2)!;
  final next = (BigInt.parse(digits) + BigInt.one).toString();
  return '${match.group(1)}${next.padLeft(digits.length, '0')}';
}

final _ambiguousRing = RegExp(r'[OI]\d|\d[OI]');

class ChickFormScreen extends ConsumerStatefulWidget {
  const ChickFormScreen({super.key, required this.nestId, this.chickId});

  final String nestId;
  final String? chickId;

  @override
  ConsumerState<ChickFormScreen> createState() => _ChickFormScreenState();
}

class _ChickFormScreenState extends ConsumerState<ChickFormScreen> {
  String _species = 'unknown';
  String _ring = '';
  String _weight = '';
  String _sex = '?';
  String _wing = '';
  String? _ringedOn;
  DateTime? _createdAt;
  ChickDraft? _baseline;
  bool _sexTouched = false;
  bool _dateTouched = false;
  bool _resumed = false;
  bool _loading = true;
  bool _saving = false;
  int _epoch = 0;
  Set<String> _otherRings = {};
  final _scroll = ScrollController();

  bool get _isNew => widget.chickId == null;

  late final NestFormDrafts _drafts = ref.read(nestFormDraftsProvider.notifier);

  String get _draftKey => newChickDraftKey(widget.nestId);

  ChickDraft get _snapshot => ChickDraft(
    ring: _ring,
    weight: _weight,
    sex: _sex,
    wing: _wing,
    ringedOn: _ringedOn,
    sexTouched: _sexTouched,
    dateTouched: _dateTouched,
  );

  bool get _dirty {
    final base = _baseline;
    if (base == null) return false;
    final now = _snapshot;
    return _isNew ? !now.isBlank : !now.sameValues(base);
  }

  void _changed(VoidCallback change) {
    setState(change);
    if (!_isNew) return;
    if (_dirty) {
      _drafts.keep(_draftKey, _snapshot);
    } else {
      _drafts.drop(_draftKey);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(appDatabaseProvider);
    final nest = await ref.read(nestsDaoProvider).nestById(widget.nestId);
    _species = nest?.species ?? 'unknown';
    final id = widget.chickId;
    final siblings =
        await (db.select(db.nestChicks)..where(
              (c) => c.nestId.equals(widget.nestId) & c.deletedAt.isNull(),
            ))
            .get();
    _otherRings = {
      for (final c in siblings)
        if (c.id != id && (c.ringNumber ?? '').isNotEmpty)
          c.ringNumber!.toUpperCase(),
    };
    if (id != null) {
      final row = await (db.select(
        db.nestChicks,
      )..where((c) => c.id.equals(id))).getSingleOrNull();
      if (row != null) {
        _ring = row.ringNumber ?? '';
        _weight = row.weightG?.toString() ?? '';
        _sex = row.sex;
        _wing = row.wingMm?.toString() ?? '';
        _ringedOn = row.ringedOn;
        _createdAt = row.createdAt;
      }
    } else {
      _ringedOn = SbFormat.isoDate(ref.read(clockProvider).now());
      final draft = _drafts.read<ChickDraft>(_draftKey);
      if (draft != null) {
        _resumed = true;
        _ring = draft.ring;
        _weight = draft.weight;
        _sex = draft.sex;
        _wing = draft.wing;
        _sexTouched = draft.sexTouched;
        _dateTouched = draft.dateTouched;
        if (draft.dateTouched) _ringedOn = draft.ringedOn;
      }
    }
    _baseline = _snapshot;
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _reloadSpecies() async {
    final nest = await ref.read(nestsDaoProvider).nestById(widget.nestId);
    if (!mounted) return;
    setState(() => _species = nest?.species ?? 'unknown');
  }

  int? get _wingMm {
    final value = parseNonNegative(_wing);
    return value == null || value == 0 ? null : value;
  }

  bool get _ringedFuture {
    final on = SbFormat.parseIsoDate(_ringedOn);
    if (on == null) return false;
    final now = ref.read(clockProvider).now();
    return on.isAfter(DateTime(now.year, now.month, now.day));
  }

  String? get _weightError {
    final f = t.nests.chick;
    if (!isBlankOrNonNegative(_weight)) {
      return t.nests.validation.number(field: f.weight_g);
    }
    final value = parseNonNegative(_weight);
    return value == 0 ? t.nests.validation.min_one(field: f.weight_g) : null;
  }

  String? get _wingError {
    final f = t.nests.chick;
    if (!isBlankOrNonNegative(_wing)) {
      return t.nests.validation.number(field: f.wing_mm);
    }
    final value = parseNonNegative(_wing);
    return value == 0 ? t.nests.validation.min_one(field: f.wing_mm) : null;
  }

  String? get _ringError => _ring.length > 32
      ? t.nests.validation.too_long(field: t.nests.chick.ring_number, max: '32')
      : null;

  String? get _ringedError =>
      _ringedFuture ? t.nests.validation.ringed_future : null;

  String? get _ringWarning {
    final ring = _ring.trim().toUpperCase();
    if (ring.isEmpty) return null;
    if (_otherRings.contains(ring)) return t.nests.validation.ring_duplicate;
    if (_ambiguousRing.hasMatch(ring)) {
      return t.nests.validation.ring_ambiguous;
    }
    return null;
  }

  int? get _ageDays => chickAgeDays(species: _species, wingMm: _wingMm);

  DateTime? get _birth {
    final measured = SbFormat.parseIsoDate(_ringedOn);
    return measured == null ? null : chickBirthDate(measured, _ageDays);
  }

  bool get _tableSpecies =>
      _species == 'pygargus' ||
      _species == 'cyaneus' ||
      _species == 'aeruginosus';

  int get _tableMin => codes.wingAgeTable.keys.reduce((a, b) => a < b ? a : b);

  int get _tableMax => codes.wingAgeTable.keys.reduce((a, b) => a > b ? a : b);

  bool get _outOfTable => _tableSpecies && _wingMm != null && _ageDays == null;

  bool get _pinnedAtMax {
    final reference = codes.wingAgeTable[_tableMin];
    final first = switch (_species) {
      'pygargus' => reference?.pygargus,
      'cyaneus' => reference?.cyaneus,
      _ => reference?.aeruginosus,
    };
    return first != null && _wingMm != null && _wingMm! > first;
  }

  List<String> _errors() => [
    ?_weightError,
    ?_wingError,
    ?_ringError,
    ?_ringedError,
  ];

  Future<void> _save({bool next = false}) async {
    if (_saving || _errors().isNotEmpty) return;
    setState(() => _saving = true);
    final now = ref.read(clockProvider).now().toUtc();
    final me = ref.read(currentUserProvider);
    final ring = _ring.trim().toUpperCase();
    final birth = _birth;
    await ref
        .read(nestsDaoProvider)
        .saveChick(
          NestChicksCompanion(
            id: Value(widget.chickId ?? const Uuid().v7()),
            nestId: Value(widget.nestId),
            authorId: widget.chickId == null
                ? Value(me?.id)
                : const Value.absent(),
            createdAt: Value((_createdAt ?? now).toUtc()),
            updatedAt: Value(now),
            ringNumber: Value(ring.isEmpty ? null : ring),
            weightG: Value(parseNonNegative(_weight)),
            sex: Value(_sex),
            wingMm: Value(_wingMm),
            ringedOn: Value(_ringedOn),
            ageDays: Value(_ageDays),
            birthOn: Value(birth == null ? null : SbFormat.isoDate(birth)),
            syncError: const Value(null),
          ),
          now: now,
        );
    if (_isNew) _drafts.drop(_draftKey);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    SbToast.show(context, message: t.nests.chick.saved);
    if (!next) {
      context.pop();
      return;
    }
    final suggested = nextRing(ring);
    setState(() {
      if (ring.isNotEmpty) _otherRings = {..._otherRings, ring};
      _saving = false;
      _resumed = false;
      _ring = suggested ?? '';
      _weight = '';
      _wing = '';
      _sex = '?';
      _sexTouched = false;
      _epoch++;
    });
    _baseline = _snapshot;
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Future<bool> _confirmDiscard({required bool edit}) => showSbConfirm(
    context: context,
    title: edit
        ? t.nests.draft.discard_edit_title
        : t.nests.draft.discard_chick_title,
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
    _drafts.drop(_draftKey);
    setState(() {
      _resumed = false;
      _ring = '';
      _weight = '';
      _wing = '';
      _sex = '?';
      _sexTouched = false;
      _dateTouched = false;
      _ringedOn = SbFormat.isoDate(ref.read(clockProvider).now());
      _epoch++;
    });
  }

  Future<void> _close() async {
    if (!_isNew && _dirty && !await _confirmDiscard(edit: true)) return;
    if (mounted) context.pop();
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

  Widget _ageAid(BuildContext context) {
    final sb = context.sb;
    final ui = t.nests.form_ui;
    final days = _ageDays;
    final birth = _birth;
    final hasWing = _wingMm != null;
    if (!_tableSpecies) {
      final label = speciesLabel(_species);
      return QaId(
        NestsKeys.chickAgePreview,
        child: SbCard(
          tone: SbTone.warning,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  '${t.nests.chick.species_line(species: label.isEmpty ? label : '${label[0].toLowerCase()}${label.substring(1)}')}\n${t.nests.chick.age_needs_species}',
                  style: sb.text.bodySmall,
                ),
              ),
              const SizedBox(height: 12),
              SbButton(
                qaKey: NestsKeys.chickSetSpecies,
                label: t.nests.chick.set_species,
                kind: SbButtonKind.outline,
                expanded: true,
                onPressed: () async {
                  await context.push('/nests/${widget.nestId}/edit');
                  await _reloadSpecies();
                },
              ),
            ],
          ),
        ),
      );
    }
    if (!hasWing) return const SizedBox.shrink();
    final gauge = ChickAgeGauge(
      minDays: _tableMin,
      maxDays: _tableMax,
      ageDays: days,
      outOfTable: _outOfTable,
      pinnedAtMax: _pinnedAtMax,
    );
    final label = speciesLabel(_species);
    final species = label.isEmpty
        ? label
        : '${label[0].toLowerCase()}${label.substring(1)}';
    final needsDate = days != null && birth == null;
    final warn = _outOfTable || days == null || needsDate;
    final warnText = needsDate
        ? t.nests.chick.age_needs_ringed_on
        : ui.age_out(min: '$_tableMin', max: '$_tableMax');
    final ageLine = _sex == 'female' || _sex == 'female_probable'
        ? ui.age_line_female
        : ui.age_line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gauge,
        const SizedBox(height: 12),
        QaId(
          NestsKeys.chickAgePreview,
          child: SbCard(
            child: Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SbIcon(SbIcons.wingRuler, size: 28, color: sb.colors.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: warn
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 20,
                                color: sb.colors.warning,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  warnText,
                                  style: sb.text.titleSmall.copyWith(
                                    color: sb.colors.warning,
                                  ),
                                ),
                              ),
                            ],
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ageLine(
                                  days: '$days',
                                  date: SbFormat.date(birth!),
                                ),
                                style: sb.text.titleSmall,
                              ),
                              Text(
                                ui.age_table(species: species),
                                style: sb.text.caption.copyWith(
                                  color: sb.colors.inkMuted,
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.chickId == null
        ? t.nests.chick_title
        : t.nests.chick_edit_title;
    if (_loading) {
      return Scaffold(
        appBar: _bar(title),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: SbSkeleton(kind: SbSkeletonKind.list, count: 3),
        ),
      );
    }
    final sb = context.sb;
    final errors = _errors();
    final f = t.nests.chick;
    final wingWarning = _outOfTable ? f.wing_unusual : null;
    final ringWarning = _ringWarning;
    return PopScope(
      canPop: _isNew || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: _bar(title),
        body: QaId(
          NestsKeys.chickScreen,
          child: ListView(
            controller: _scroll,
            padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
            children: [
              if (_resumed) ...[
                SbNotice(
                  message: t.nests.draft.resumed_chick,
                  icon: Icons.edit_note_rounded,
                  qaKey: NestsKeys.draftNotice,
                  action: SbNoticeAction(
                    label: t.nests.draft.discard,
                    qaKey: NestsKeys.draftDiscard,
                    onTap: _abandon,
                  ),
                ),
                const SizedBox(height: 12),
              ],
              FormDate(
                qaKey: NestsKeys.chickRingedOn,
                label: f.ringed_on,
                value: _ringedOn,
                allowFuture: false,
                isDefault: _isNew && !_dateTouched,
                errorText: _ringedError,
                onChanged: (v) => _changed(() {
                  _dateTouched = true;
                  _ringedOn = v;
                }),
              ),
              const SizedBox(height: 16),
              UpperCaseTextField(
                key: ValueKey('ring$_epoch'),
                qaKey: NestsKeys.chickRingNumber,
                label: f.ring_number,
                value: _ring,
                errorText: _ringError,
                onChanged: (v) => _changed(() => _ring = v),
              ),
              if (ringWarning != null) ...[
                const SizedBox(height: 8),
                FormWarning(
                  qaKey: '${NestsKeys.chickRingNumber}.warning',
                  message: ringWarning,
                ),
              ],
              const SizedBox(height: 16),
              FormText(
                qaKey: NestsKeys.chickWingMm,
                label: f.wing_mm,
                value: _wing,
                number: true,
                helpId: 'wing_mm',
                errorText: _wingError,
                onChanged: (v) => _changed(() => _wing = v),
              ),
              if (wingWarning != null) ...[
                const SizedBox(height: 8),
                FormWarning(
                  qaKey: '${NestsKeys.chickWingMm}.warning',
                  message: wingWarning,
                ),
              ],
              const SizedBox(height: 16),
              _ageAid(context),
              const SizedBox(height: 16),
              FormText(
                qaKey: NestsKeys.chickWeightG,
                label: f.weight_g,
                value: _weight,
                number: true,
                errorText: _weightError,
                onChanged: (v) => _changed(() => _weight = v),
              ),
              const SizedBox(height: 16),
              FormChoice<String>(
                qaKey: NestsKeys.chickSex,
                label: f.sex,
                value: _sex,
                perRow: 2,
                isDefault: _isNew && !_sexTouched,
                choices: [
                  for (final s in codes.chickSexes)
                    SbChoice(
                      value: s,
                      label: chickSexLabel(s),
                      code: s == '?' ? 'unknown' : s,
                    ),
                ],
                onChanged: (v) => _changed(() {
                  _sexTouched = true;
                  _sex = v;
                }),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SbStickyActionBar(
          reason: errors.isEmpty ? null : t.nests.validation.fix_fields,
          reasonQaKey: NestsKeys.chickValidationError,
          secondary: _isNew
              ? SbButton(
                  qaKey: NestsKeys.chickSaveNext,
                  label: f.save_next,
                  kind: SbButtonKind.tonal,
                  expanded: true,
                  onPressed: errors.isEmpty && !_saving
                      ? () => _save(next: true)
                      : null,
                )
              : null,
          primary: SbButton(
            qaKey: NestsKeys.chickSave,
            label: t.common.save,
            expanded: true,
            leading: const Icon(Icons.check_rounded),
            loading: _saving,
            onPressed: errors.isEmpty && !_saving ? _save : null,
          ),
        ),
      ),
    );
  }
}
