import 'package:drift/drift.dart' show Value;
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
import '../glossary/field_help.dart';
import 'chick_age_gauge.dart';
import 'form_widgets.dart';
import 'nest_rules.dart';
import 'nests_keys.dart';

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
  bool _loading = true;
  bool _saving = false;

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
    }
    if (mounted) setState(() => _loading = false);
  }

  int? get _wingMm {
    final value = parseNonNegative(_wing);
    return value == null || value == 0 ? null : value;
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

  List<String> _errors() {
    final f = t.nests.chick;
    final v = t.nests.validation;
    return [
      if (!isBlankOrNonNegative(_weight)) v.number(field: f.weight_g),
      if (!isBlankOrNonNegative(_wing)) v.number(field: f.wing_mm),
      if (_ring.length > 32) v.too_long(field: f.ring_number, max: '32'),
    ];
  }

  Future<void> _save() async {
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
    if (!mounted) return;
    SbToast.show(context, message: t.nests.chick.saved);
    context.pop();
  }

  PreferredSizeWidget _bar(String title) => SbAppBar.preferred(
    context,
    SbAppBar(
      title: title,
      leading: SbLeading.close,
      onLeading: () => context.pop(),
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
      if (!hasWing) return const SizedBox.shrink();
      return QaId(
        NestsKeys.chickAgePreview,
        child: SbCard(
          tone: SbTone.warning,
          child: Text(
            t.nests.chick.age_needs_species,
            style: sb.text.bodySmall,
          ),
        ),
      );
    }
    final gauge = ChickAgeGauge(
      minDays: _tableMin,
      maxDays: _tableMax,
      ageDays: days,
      outOfTable: _outOfTable,
      pinnedAtMax: _pinnedAtMax,
    );
    if (!hasWing) return gauge;
    final label = speciesLabel(_species);
    final species = label.isEmpty
        ? label
        : '${label[0].toLowerCase()}${label.substring(1)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        gauge,
        const SizedBox(height: 12),
        QaId(
          NestsKeys.chickAgePreview,
          child: SbCard(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SbIcon(SbIcons.wingRuler, size: 28, color: sb.colors.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: _outOfTable || days == null || birth == null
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
                                ui.age_out(
                                  min: '$_tableMin',
                                  max: '$_tableMax',
                                ),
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
                              ui.age_line(
                                days: '$days',
                                date: SbFormat.date(birth),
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
    return Scaffold(
      appBar: _bar(title),
      body: QaId(
        NestsKeys.chickScreen,
        child: ListView(
          padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
          children: [
            FormText(
              qaKey: NestsKeys.chickRingNumber,
              label: f.ring_number,
              value: _ring,
              mono: true,
              onChanged: (v) => setState(() => _ring = v),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                Expanded(child: SbGroupHeader(label: t.nests.form_ui.wing_group)),
                const FieldHelpButton(qaKey: NestsKeys.chickWingMm, fieldId: 'wing_mm'),
              ],
            ),
            const FieldHelpText(fieldId: 'wing_mm'),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: SbStepper(
                    qaKey: NestsKeys.chickWingMm,
                    label: f.wing_mm,
                    max: 999,
                    value: int.tryParse(_wing.trim()) ?? 0,
                    incrementLabel: t.nests.form_ui.increase(field: f.wing_mm),
                    decrementLabel: t.nests.form_ui.decrease(field: f.wing_mm),
                    onChanged: (v) => setState(() => _wing = '$v'),
                  ),
                ),
                const SizedBox(width: 8),
                Text('mm', style: sb.text.titleSmall),
              ],
            ),
            const SizedBox(height: 16),
            _ageAid(context),
            const SizedBox(height: 16),
            FormDate(
              qaKey: NestsKeys.chickRingedOn,
              label: f.ringed_on,
              value: _ringedOn,
              onChanged: (v) => setState(() => _ringedOn = v),
            ),
            const SizedBox(height: 16),
            FormChoice<String>(
              qaKey: NestsKeys.chickSex,
              label: f.sex,
              value: _sex,
              perRow: 2,
              choices: [
                for (final s in codes.chickSexes)
                  SbChoice(
                    value: s,
                    label: chickSexLabel(s),
                    code: s == '?' ? 'unknown' : s,
                  ),
              ],
              onChanged: (v) => setState(() => _sex = v),
            ),
            const SizedBox(height: 16),
            FormText(
              qaKey: NestsKeys.chickWeightG,
              label: f.weight_g,
              value: _weight,
              number: true,
              errorText: isBlankOrNonNegative(_weight)
                  ? null
                  : t.nests.validation.number(field: f.weight_g),
              onChanged: (v) => setState(() => _weight = v),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SbStickyActionBar(
        reason: errors.isEmpty ? null : errors.join('\n'),
        primary: SbButton(
          qaKey: NestsKeys.chickSave,
          label: t.common.save,
          expanded: true,
          leading: const Icon(Icons.check_rounded),
          loading: _saving,
          onPressed: errors.isEmpty && !_saving ? _save : null,
        ),
      ),
    );
  }
}
