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
import '../../i18n/strings.g.dart';
import 'form_widgets.dart';
import 'nest_rules.dart';
import 'nests_keys.dart';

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
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = widget.visitId;
    if (id != null) {
      final db = ref.read(appDatabaseProvider);
      final row = await (db.select(db.nestVisits)..where((v) => v.id.equals(id)))
          .getSingleOrNull();
      if (row != null) {
        _visitedAt = row.visitedAt.toLocal();
        _eggs = row.eggsSeen?.toString() ?? '';
        _chicks = row.chicksSeen?.toString() ?? '';
        _notes = row.notes ?? '';
        _createdAt = row.createdAt;
      }
    }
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

  Future<void> _pickDateTime() async {
    final now = ref.read(clockProvider).now();
    final date = await showDatePicker(
      context: context,
      initialDate: _visitedAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_visitedAt),
    );
    if (time == null) return;
    setState(() {
      _visitedAt =
          DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    if (_saving || _errors().isNotEmpty) return;
    setState(() => _saving = true);
    final now = ref.read(clockProvider).now().toUtc();
    final me = ref.read(currentUserProvider);
    final notes = _notes.trim();
    await ref.read(nestsDaoProvider).saveVisit(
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
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t.nests.visit.saved)),
    );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.visitId == null
        ? t.nests.visit_title
        : t.nests.visit_edit_title;
    if (_loading) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final errors = _errors();
    final f = t.nests.visit;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: QaId(
        NestsKeys.visitScreen,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            QaId(
              NestsKeys.visitVisitedAt,
              child: InkWell(
                onTap: _pickDateTime,
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: f.visited_at,
                    suffixIcon: const Icon(Icons.event),
                  ),
                  child: Text(displayDateTime.format(_visitedAt)),
                ),
              ),
            ),
            const SizedBox(height: 12),
            FormText(
              qaKey: NestsKeys.visitEggsSeen,
              label: f.eggs_seen,
              value: _eggs,
              number: true,
              onChanged: (v) => setState(() => _eggs = v),
            ),
            const SizedBox(height: 12),
            FormText(
              qaKey: NestsKeys.visitChicksSeen,
              label: f.chicks_seen,
              value: _chicks,
              number: true,
              onChanged: (v) => setState(() => _chicks = v),
            ),
            const SizedBox(height: 12),
            FormText(
              qaKey: NestsKeys.visitNotes,
              label: f.notes,
              value: _notes,
              maxLines: 4,
              onChanged: (v) => setState(() => _notes = v),
            ),
            if (errors.isNotEmpty) ...[
              const SizedBox(height: 12),
              QaId(
                NestsKeys.visitValidationError,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in errors)
                      Text(
                        e,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            QaId(
              NestsKeys.visitSave,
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
