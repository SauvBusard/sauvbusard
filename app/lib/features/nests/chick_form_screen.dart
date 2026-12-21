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
import '../../core/ui/choice_field.dart';
import '../../i18n/strings.g.dart';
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
    _load();
  }

  Future<void> _load() async {
    final db = ref.read(appDatabaseProvider);
    final nest = await ref.read(nestsDaoProvider).nestById(widget.nestId);
    _species = nest?.species ?? 'unknown';
    final id = widget.chickId;
    if (id != null) {
      final row = await (db.select(db.nestChicks)..where((c) => c.id.equals(id)))
          .getSingleOrNull();
      if (row != null) {
        _ring = row.ringNumber ?? '';
        _weight = row.weightG?.toString() ?? '';
        _sex = row.sex;
        _wing = row.wingMm?.toString() ?? '';
        _ringedOn = row.ringedOn;
        _createdAt = row.createdAt;
      }
    } else {
      _ringedOn = isoDate(ref.read(clockProvider).now());
    }
    if (mounted) setState(() => _loading = false);
  }

  int? get _wingMm {
    final value = parseNonNegative(_wing);
    return value == null || value == 0 ? null : value;
  }

  int? get _ageDays => chickAgeDays(species: _species, wingMm: _wingMm);

  DateTime? get _birth {
    final measured = parseIsoDate(_ringedOn);
    return measured == null ? null : chickBirthDate(measured, _ageDays);
  }

  String? get _agePreview {
    final days = _ageDays;
    final birth = _birth;
    if (_wingMm == null) return null;
    if (!codes.speciesNationalCode.containsKey(_species) ||
        _species == 'macrourus' ||
        _species == 'maillardi' ||
        _species == 'unknown') {
      return t.nests.chick.age_needs_species;
    }
    if (days == null || birth == null) return t.nests.chick.age_unknown;
    return t.nests.chick.age_preview(days: '$days', date: displayDate.format(birth));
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
    await ref.read(nestsDaoProvider).saveChick(
          NestChicksCompanion(
            id: Value(widget.chickId ?? const Uuid().v7()),
            nestId: Value(widget.nestId),
            authorId:
                widget.chickId == null ? Value(me?.id) : const Value.absent(),
            createdAt: Value((_createdAt ?? now).toUtc()),
            updatedAt: Value(now),
            ringNumber: Value(ring.isEmpty ? null : ring),
            weightG: Value(parseNonNegative(_weight)),
            sex: Value(_sex),
            wingMm: Value(_wingMm),
            ringedOn: Value(_ringedOn),
            ageDays: Value(_ageDays),
            birthOn: Value(birth == null ? null : isoDate(birth)),
            syncError: const Value(null),
          ),
          now: now,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t.nests.chick.saved)),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.chickId == null
        ? t.nests.chick_title
        : t.nests.chick_edit_title;
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final errors = _errors();
    final f = t.nests.chick;
    final preview = _agePreview;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: QaId(
        NestsKeys.chickScreen,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            FormText(
              qaKey: NestsKeys.chickRingNumber,
              label: f.ring_number,
              value: _ring,
              upper: true,
              onChanged: (v) => setState(() => _ring = v),
            ),
            const SizedBox(height: 12),
            FormText(
              qaKey: NestsKeys.chickWeightG,
              label: f.weight_g,
              value: _weight,
              number: true,
              onChanged: (v) => setState(() => _weight = v),
            ),
            const SizedBox(height: 12),
            ChoiceField<String>(
              qaKey: NestsKeys.chickSex,
              label: f.sex,
              value: _sex,
              options: [
                for (final s in codes.chickSexes)
                  ChoiceOption(
                    value: s,
                    label: chickSexLabel(s),
                    code: s == '?' ? 'unknown' : s,
                  ),
              ],
              onChanged: (v) => setState(() => _sex = v),
            ),
            const SizedBox(height: 12),
            FormText(
              qaKey: NestsKeys.chickWingMm,
              label: f.wing_mm,
              value: _wing,
              number: true,
              onChanged: (v) => setState(() => _wing = v),
            ),
            const SizedBox(height: 12),
            FormDate(
              qaKey: NestsKeys.chickRingedOn,
              label: f.ringed_on,
              value: _ringedOn,
              onChanged: (v) => setState(() => _ringedOn = v),
            ),
            if (preview != null) ...[
              const SizedBox(height: 12),
              QaId(
                NestsKeys.chickAgePreview,
                child: Text(
                  preview,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
            if (errors.isNotEmpty) ...[
              const SizedBox(height: 12),
              for (final e in errors)
                Text(
                  e,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
            const SizedBox(height: 24),
            QaId(
              NestsKeys.chickSave,
              child: FilledButton.icon(
                onPressed: errors.isEmpty && !_saving ? _save : null,
                icon: const Icon(Icons.check),
                label: Text(t.common.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
