import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';

class AuditEntry {
  const AuditEntry({
    required this.actor,
    required this.entityType,
    required this.entityId,
    required this.day,
  });

  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
    actor: json['actor_pseudonym'] as String? ?? '',
    entityType: json['entity_type'] as String? ?? '',
    entityId: json['entity_id'] as String? ?? '',
    day: json['day'] as String? ?? '',
  );

  final String actor;
  final String entityType;
  final String entityId;
  final String day;
}

class AuditScreen extends ConsumerStatefulWidget {
  const AuditScreen({super.key});

  @override
  ConsumerState<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends ConsumerState<AuditScreen> {
  final List<AuditEntry> _items = [];
  String? _cursor;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final page = await ref
          .read(apiClientProvider)
          .get(
            '/admin/audit',
            (d) => d as Map<String, dynamic>,
            query: {'limit': 50, if (_cursor != null) 'cursor': _cursor},
          );
      if (!mounted) return;
      setState(() {
        _items.addAll([
          for (final e in (page['items'] as List<dynamic>? ?? const []))
            AuditEntry.fromJson(e as Map<String, dynamic>),
        ]);
        _cursor = page['next_cursor'] as String?;
        _loading = false;
      });
    } on ApiException {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  String _entityLabel(String type) => switch (type) {
    'observation' => t.settings.audit.observation,
    'nest' => t.settings.audit.nest,
    'export' => t.settings.audit.export,
    _ => type,
  };

  @override
  Widget build(BuildContext context) {
    return QaId(
      SettingsKeys.auditScreen,
      child: Scaffold(
        appBar: AppBar(title: Text(t.settings.audit_title)),
        body: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(t.settings.audit.intro),
            ),
            for (var i = 0; i < _items.length; i++)
              QaId(
                SettingsKeys.auditItem(i),
                child: ListTile(
                  title: Text(
                    '${_items[i].actor} – ${_entityLabel(_items[i].entityType)} ${_items[i].entityId}',
                  ),
                  subtitle: Text(_items[i].day),
                ),
              ),
            if (!_loading && !_failed && _items.isEmpty)
              QaId(
                SettingsKeys.auditEmpty,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(t.settings.audit.empty),
                ),
              ),
            if (_failed)
              QaId(
                SettingsKeys.auditError,
                child: ListTile(
                  leading: const Icon(Icons.error_outline),
                  title: Text(t.common.error_generic),
                  trailing: TextButton(
                    onPressed: _load,
                    child: Text(t.common.retry),
                  ),
                ),
              ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!_loading && _cursor != null)
              QaId(
                SettingsKeys.auditMore,
                child: TextButton(
                  onPressed: _load,
                  child: Text(t.settings.audit.more),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
