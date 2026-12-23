import 'package:drift/drift.dart' show Value;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../core/auth/session.dart';
import '../../core/db/database.dart';
import '../../core/db/db_provider.dart';
import '../../core/device/providers.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import '../nests/form_widgets.dart' show displayDate, isoDate, parseIsoDate;
import '../settings/settings_page.dart' show leaveTo;
import 'field_day_estimate.dart';
import 'field_days_keys.dart';
import 'field_days_list_screen.dart' show modeLabel;
import 'field_days_providers.dart';

const fieldDayModes = ['car', 'bike', 'foot', 'carpool_passenger'];

class FieldDayFormScreen extends ConsumerStatefulWidget {
  const FieldDayFormScreen({super.key, this.id, this.initialDay});

  final String? id;
  final String? initialDay;

  @override
  ConsumerState<FieldDayFormScreen> createState() => _FieldDayFormScreenState();
}

class _FieldDayFormScreenState extends ConsumerState<FieldDayFormScreen> {
  final _km = TextEditingController();
  final _duration = TextEditingController();
  final _notes = TextEditingController();
  late String _day = widget.initialDay ?? localDay(ref.read(clockProvider).now());
  String _mode = 'car';
  String? _sectorId;
  FieldDay? _existing;
  bool _loading = true;
  bool _saving = false;
  bool _missing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _km.dispose();
    _duration.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.id;
    if (id != null) {
      final row = await ref.read(fieldDaysDaoProvider).byId(id);
      if (row == null || row.deletedAt != null) {
        _missing = true;
      } else {
        _existing = row;
        _day = row.day;
        _km.text = row.km.toString();
        _duration.text = formatHoursInput(row.durationMin);
        _notes.text = row.notes;
        _mode = row.mode;
        _sectorId = row.sectorId;
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  int? get _kmValue {
    final text = _km.text.trim();
    if (text.isEmpty) return 0;
    final v = int.tryParse(text);
    return v == null || v < 0 || v > 2000 ? null : v;
  }

  List<String> _errors(List<FieldDay> days) {
    final f = t.fieldDays.form;
    final today = ref.read(clockProvider).now().toLocal();
    final limit = isoDate(DateTime(today.year, today.month, today.day + 1));
    final parsed = parseIsoDate(_day);
    final clash = days.any((d) => d.day == _day && d.id != widget.id);
    return [
      if (clash && parsed != null) f.duplicate(date: displayDate.format(parsed)),
      if (_day.compareTo(limit) > 0) f.day_invalid,
      if (_kmValue == null) f.km_invalid,
      if (!parseHoursToMinutes(_duration.text).valid) f.duration_invalid,
      if (_notes.text.trim().length > 500) f.notes_too_long,
    ];
  }

  Future<void> _pickDay() async {
    final now = ref.read(clockProvider).now();
    final current = parseIsoDate(_day) ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialEntryMode: DatePickerEntryMode.input,
      helpText: t.fieldDays.form.day,
    );
    if (date != null && mounted) setState(() => _day = isoDate(date));
  }

  Future<void> _pickSector(List<SectorOption> options) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              SbListRow(
                qaKey: '${FieldDaysKeys.formSector}.option.auto',
                title: t.fieldDays.form.sector_auto,
                onTap: () => Navigator.of(sheet).pop(''),
              ),
              for (final o in options)
                SbListRow(
                  qaKey: '${FieldDaysKeys.formSector}.option.${o.id}',
                  title: o.name,
                  onTap: () => Navigator.of(sheet).pop(o.id),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _sectorId = picked.isEmpty ? null : picked);
    }
  }

  Future<void> _save(List<FieldDay> days) async {
    if (_saving || _errors(days).isNotEmpty) return;
    setState(() => _saving = true);
    final now = ref.read(clockProvider).now().toUtc();
    final me = ref.read(currentUserProvider);
    final existing = _existing;
    final km = _kmValue!;
    final notes = _notes.text.trim();
    await ref.read(fieldDaysDaoProvider).saveLocal(
          FieldDaysCompanion(
            id: Value(existing?.id ?? const Uuid().v7()),
            authorId: existing == null ? Value(me?.id) : const Value.absent(),
            authorPseudonym: existing == null
                ? Value(me?.pseudonym)
                : const Value.absent(),
            day: Value(_day),
            km: Value(km),
            durationMin: Value(parseHoursToMinutes(_duration.text).minutes),
            mode: Value(_mode),
            sectorId: Value(_sectorId),
            notes: Value(notes),
            staff: existing == null
                ? Value(me?.staff ?? false)
                : const Value.absent(),
            countedKm: Value(_mode == 'carpool_passenger' ? 0 : km),
            createdAt: Value((existing?.createdAt ?? now).toUtc()),
            updatedAt: Value(now),
            deletedAt: const Value(null),
            updatedBy: Value(me?.id),
            syncError: const Value(null),
          ),
          now: now,
        );
    if (!mounted) return;
    SbToast.show(context, message: t.fieldDays.form.saved);
    leaveTo(context, '/settings/field-days');
  }

  Future<void> _delete() async {
    final existing = _existing;
    if (existing == null || _saving) return;
    final f = t.fieldDays.form;
    final ok = await showSbConfirm(
      context: context,
      title: f.delete_title,
      message: f.delete_message,
      confirmLabel: f.delete,
      cancelLabel: t.common.cancel,
      destructive: true,
      confirmQaKey: FieldDaysKeys.formDeleteConfirm,
    );
    if (!ok || !mounted) return;
    await ref
        .read(fieldDaysDaoProvider)
        .softDelete(existing.id, ref.read(clockProvider).now());
    if (!mounted) return;
    SbToast.show(context, message: f.deleted);
    leaveTo(context, '/settings/field-days');
  }

  PreferredSizeWidget _bar(String title) => SbAppBar.preferred(
        context,
        SbAppBar(
          title: title,
          leading: SbLeading.close,
          onLeading: () => leaveTo(context, '/settings/field-days'),
          leadingLabel: t.common.close,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final f = t.fieldDays.form;
    final title = widget.id == null ? f.title_new : f.title_edit;
    if (_loading) {
      return Scaffold(
        appBar: _bar(title),
        body: const Padding(
          padding: EdgeInsets.all(16),
          child: SbSkeleton(kind: SbSkeletonKind.list, count: 3),
        ),
      );
    }
    if (_missing) {
      return Scaffold(
        appBar: _bar(title),
        body: SbEmptyState(title: f.not_found),
      );
    }
    final sb = context.sb;
    final days = ref.watch(liveFieldDaysProvider).value ?? const <FieldDay>[];
    final sectors = ref.watch(sectorOptionsProvider).value ?? const [];
    final user = ref.watch(currentUserProvider);
    final activity = ref.watch(dayActivityProvider(_day)).value;
    final estimate = activity == null
        ? null
        : estimateFieldDay(activity.points, _day, home: homeOf(user));
    final errors = _errors(days);
    final parsedDay = parseIsoDate(_day);
    final sectorName = _sectorId == null
        ? f.sector_auto
        : sectors.where((o) => o.id == _sectorId).map((o) => o.name).firstOrNull ??
            f.sector_auto;
    return Scaffold(
      appBar: _bar(title),
      body: QaId(
        FieldDaysKeys.formScreen,
        child: ListView(
          padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
          children: [
            SbPickerField(
              qaKey: FieldDaysKeys.formDay,
              label: f.day,
              value: parsedDay == null ? _day : displayDate.format(parsedDay),
              leading: const Icon(Icons.event_rounded),
              onTap: _pickDay,
            ),
            const SizedBox(height: 20),
            SbTextField(
              qaKey: FieldDaysKeys.formKm,
              controller: _km,
              label: f.km,
              hint: '0',
              helper: f.km_hint,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(4),
              ],
              onChanged: (_) => setState(() {}),
            ),
            if (estimate != null) ...[
              const SizedBox(height: 8),
              QaId(
                FieldDaysKeys.formEstimate,
                child: Text(
                  estimate.partial
                      ? f.estimate_partial(km: estimate.km)
                      : f.estimate(km: estimate.km),
                  style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: SbButton(
                  qaKey: FieldDaysKeys.formUseEstimate,
                  label: f.use_estimate,
                  kind: SbButtonKind.text,
                  leading: const Icon(Icons.auto_fix_high_rounded),
                  onPressed: () => setState(() => _km.text = '${estimate.km}'),
                ),
              ),
            ],
            const SizedBox(height: 12),
            SbTextField(
              qaKey: FieldDaysKeys.formDuration,
              controller: _duration,
              label: f.duration,
              hint: f.duration_hint,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                LengthLimitingTextInputFormatter(5),
              ],
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            Text(f.mode, style: sb.text.label),
            const SizedBox(height: 8),
            SbSegmented<String>(
              groupLabel: f.mode,
              value: _mode,
              perRow: 2,
              onChanged: (v) => setState(() => _mode = v),
              optionQaKey: (c) => FieldDaysKeys.formMode(c.value),
              choices: [
                for (final m in fieldDayModes)
                  SbChoice(value: m, label: modeLabel(m)),
              ],
            ),
            if (_mode == 'carpool_passenger') ...[
              const SizedBox(height: 8),
              QaId(
                FieldDaysKeys.formPassengerHelp,
                child: Text(
                  f.passenger_help,
                  style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
                ),
              ),
            ],
            const SizedBox(height: 20),
            SbPickerField(
              qaKey: FieldDaysKeys.formSector,
              label: f.sector,
              value: sectorName,
              leading: const Icon(Icons.map_outlined),
              onTap: () => _pickSector(sectors),
            ),
            const SizedBox(height: 20),
            SbTextField(
              qaKey: FieldDaysKeys.formNotes,
              controller: _notes,
              label: f.notes,
              minLines: 2,
              maxLines: 4,
              keyboardType: TextInputType.multiline,
              onChanged: (_) => setState(() {}),
            ),
            if (_existing != null) ...[
              const SizedBox(height: 24),
              SbButton(
                qaKey: FieldDaysKeys.formDelete,
                label: f.delete,
                kind: SbButtonKind.dangerOutline,
                expanded: true,
                leading: const Icon(Icons.delete_outline_rounded),
                onPressed: _delete,
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SbStickyActionBar(
        reason: errors.isEmpty ? null : errors.join('\n'),
        reasonQaKey: FieldDaysKeys.formError,
        primary: SbButton(
          qaKey: FieldDaysKeys.formSave,
          label: f.save,
          expanded: true,
          leading: const Icon(Icons.check_rounded),
          loading: _saving,
          onPressed: errors.isEmpty && !_saving ? () => _save(days) : null,
        ),
      ),
    );
  }
}
