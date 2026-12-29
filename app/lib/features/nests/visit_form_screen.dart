import 'package:drift/drift.dart' show Value;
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
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'form_widgets.dart';
import 'nest_form_drafts.dart';
import 'nest_rules.dart';
import 'nests_keys.dart';

class VisitDraft {
  const VisitDraft({
    required this.visitedAt,
    required this.dateTouched,
    required this.eggs,
    required this.chicks,
    required this.notes,
  });

  final DateTime visitedAt;
  final bool dateTouched;
  final String eggs;
  final String chicks;
  final String notes;

  bool get isBlank =>
      !dateTouched && eggs.isEmpty && chicks.isEmpty && notes.isEmpty;

  bool sameValues(VisitDraft other) =>
      visitedAt == other.visitedAt &&
      eggs == other.eggs &&
      chicks == other.chicks &&
      notes == other.notes;
}

class VisitFormScreen extends ConsumerStatefulWidget {
  const VisitFormScreen({super.key, required this.nestId, this.visitId});

  final String nestId;
  final String? visitId;

  @override
  ConsumerState<VisitFormScreen> createState() => _VisitFormScreenState();
}

class _VisitFormScreenState extends ConsumerState<VisitFormScreen> {
  late DateTime _visitedAt = ref.read(clockProvider).now();
  String _eggs = '';
  String _chicks = '';
  String _notes = '';
  DateTime? _createdAt;
  VisitDraft? _baseline;
  bool _dateTouched = false;
  bool _resumed = false;
  bool _loading = true;
  bool _saving = false;

  bool get _isNew => widget.visitId == null;

  late final NestFormDrafts _drafts = ref.read(nestFormDraftsProvider.notifier);

  String get _draftKey => newVisitDraftKey(widget.nestId);

  VisitDraft get _snapshot => VisitDraft(
    visitedAt: _visitedAt,
    dateTouched: _dateTouched,
    eggs: _eggs,
    chicks: _chicks,
    notes: _notes,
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.of(context).clearSnackBars();
    });
    _load();
  }

  Future<void> _load() async {
    final id = widget.visitId;
    if (id != null) {
      final db = ref.read(appDatabaseProvider);
      final row = await (db.select(
        db.nestVisits,
      )..where((v) => v.id.equals(id))).getSingleOrNull();
      if (row != null) {
        _visitedAt = row.visitedAt.toLocal();
        _eggs = row.eggsSeen?.toString() ?? '';
        _chicks = row.chicksSeen?.toString() ?? '';
        _notes = row.notes ?? '';
        _createdAt = row.createdAt;
      }
    } else {
      final draft = _drafts.read<VisitDraft>(_draftKey);
      if (draft != null) {
        _resumed = true;
        _dateTouched = draft.dateTouched;
        if (draft.dateTouched) _visitedAt = draft.visitedAt;
        _eggs = draft.eggs;
        _chicks = draft.chicks;
        _notes = draft.notes;
      }
    }
    _baseline = _snapshot;
    if (mounted) setState(() => _loading = false);
  }

  List<String> _errors() {
    final f = t.nests.visit;
    final v = t.nests.validation;
    final now = ref.read(clockProvider).now();
    return [
      if (_visitedAt.isAfter(now.add(const Duration(minutes: 5)))) f.future,
      if (!isBlankOrNonNegative(_eggs)) v.number(field: f.eggs_seen),
      if (!isBlankOrNonNegative(_chicks)) v.number(field: f.chicks_seen),
      if (_notes.length > 2000) v.too_long(field: f.notes, max: '2000'),
    ];
  }

  String? get _eggsWarning {
    final eggs = parseNonNegative(_eggs);
    return eggs != null && eggs > 6 ? t.nests.visit.eggs_many : null;
  }

  String? get _chicksWarning {
    final eggs = parseNonNegative(_eggs);
    final chicks = parseNonNegative(_chicks);
    return eggs != null && eggs > 0 && chicks != null && chicks > eggs
        ? t.nests.visit.chicks_more_than_eggs
        : null;
  }

  Future<void> _pickDateTime() async {
    final now = ref.read(clockProvider).now();
    final date = await showDatePicker(
      context: context,
      initialDate: _visitedAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year, now.month, now.day),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_visitedAt),
    );
    if (!mounted) return;
    final at = time ?? TimeOfDay.fromDateTime(_visitedAt);
    _changed(() {
      _dateTouched = true;
      _visitedAt = DateTime(
        date.year,
        date.month,
        date.day,
        at.hour,
        at.minute,
      );
    });
  }

  Future<void> _save() async {
    if (_saving || _errors().isNotEmpty) return;
    setState(() => _saving = true);
    final now = ref.read(clockProvider).now().toUtc();
    final me = ref.read(currentUserProvider);
    final notes = _notes.trim();
    await ref
        .read(nestsDaoProvider)
        .saveVisit(
          NestVisitsCompanion(
            id: Value(widget.visitId ?? const Uuid().v7()),
            nestId: Value(widget.nestId),
            authorId: widget.visitId == null
                ? Value(me?.id)
                : const Value.absent(),
            createdAt: Value((_createdAt ?? now).toUtc()),
            updatedAt: Value(now),
            visitedAt: Value(_visitedAt.toUtc()),
            eggsSeen: Value(parseNonNegative(_eggs)),
            chicksSeen: Value(parseNonNegative(_chicks)),
            notes: Value(notes.isEmpty ? null : notes),
            syncError: const Value(null),
          ),
          now: now,
        );
    if (_isNew) _drafts.drop(_draftKey);
    if (!mounted) return;
    HapticFeedback.mediumImpact();
    SbToast.show(context, message: t.nests.visit.saved);
    context.pop();
  }

  Future<bool> _confirmDiscard({required bool edit}) => showSbConfirm(
    context: context,
    title: edit
        ? t.nests.draft.discard_edit_title
        : t.nests.draft.discard_visit_title,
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
      _dateTouched = false;
      _visitedAt = ref.read(clockProvider).now();
      _eggs = '';
      _chicks = '';
      _notes = '';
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

  @override
  Widget build(BuildContext context) {
    final title = widget.visitId == null
        ? t.nests.visit_title
        : t.nests.visit_edit_title;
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
    final f = t.nests.visit;
    final defaultDate = _isNew && !_dateTouched;
    return PopScope(
      canPop: _isNew || !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: _bar(title),
        body: QaId(
          NestsKeys.visitScreen,
          child: ListView(
            padding: EdgeInsets.fromLTRB(sb.margin, 16, sb.margin, 32),
            children: [
              if (_resumed) ...[
                SbNotice(
                  message: t.nests.draft.resumed_visit,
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
              SbPickerField(
                qaKey: NestsKeys.visitVisitedAt,
                label: f.visited_at,
                value: defaultDate
                    ? '${SbFormat.dateTime(_visitedAt)} (${t.capture.default_value})'
                    : SbFormat.dateTime(_visitedAt),
                leading: const Icon(Icons.event_rounded),
                errorText:
                    _visitedAt.isAfter(
                      ref
                          .read(clockProvider)
                          .now()
                          .add(const Duration(minutes: 5)),
                    )
                    ? f.future
                    : null,
                onTap: _pickDateTime,
              ),
              const SizedBox(height: 20),
              FormCount(
                qaKey: NestsKeys.visitEggsSeen,
                label: f.eggs_seen,
                value: _eggs,
                warning: _eggsWarning,
                onChanged: (v) => _changed(() => _eggs = v),
              ),
              const SizedBox(height: 12),
              FormCount(
                qaKey: NestsKeys.visitChicksSeen,
                label: f.chicks_seen,
                value: _chicks,
                warning: _chicksWarning,
                onChanged: (v) => _changed(() => _chicks = v),
              ),
              const SizedBox(height: 20),
              FormText(
                qaKey: NestsKeys.visitNotes,
                label: f.notes,
                value: _notes,
                maxLines: 4,
                errorText: _notes.length > 2000
                    ? t.nests.validation.too_long(field: f.notes, max: '2000')
                    : null,
                onChanged: (v) => _changed(() => _notes = v),
              ),
            ],
          ),
        ),
        bottomNavigationBar: SbStickyActionBar(
          reason: errors.isEmpty ? null : t.nests.validation.fix_fields,
          reasonQaKey: NestsKeys.visitValidationError,
          primary: SbButton(
            qaKey: NestsKeys.visitSave,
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
