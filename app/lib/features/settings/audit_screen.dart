import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/problem.dart';
import '../../core/auth/session.dart';
import '../../core/qa/qa_id.dart';
import '../../core/ui/ui.dart';
import '../../i18n/strings.g.dart';
import 'settings_keys.dart';
import 'settings_page.dart';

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
    final sb = context.sb;
    return QaId(
      SettingsKeys.auditScreen,
      child: SettingsPage(
        title: t.settings.audit_title,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              t.settings.audit.intro,
              style: sb.text.bodySmall.copyWith(color: sb.colors.inkMuted),
            ),
            const SizedBox(height: 16),
            if (_items.isNotEmpty)
              SettingsGroup(
                children: [
                  for (var i = 0; i < _items.length; i++)
                    SbListRow(
                      qaKey: SettingsKeys.auditItem(i),
                      leading: const Icon(Icons.visibility_outlined),
                      title:
                          '${_items[i].actor} \u2013 ${_entityLabel(_items[i].entityType)} ${_items[i].entityId}',
                      subtitle: _items[i].day,
                    ),
                ],
              ),
            if (!_loading && !_failed && _items.isEmpty)
              SizedBox(
                height: 280,
                child: SbEmptyState(
                  qaKey: SettingsKeys.auditEmpty,
                  icon: Icons.fact_check_outlined,
                  title: t.settings.audit.empty,
                ),
              ),
            if (_failed)
              SbErrorState(
                qaKey: SettingsKeys.auditError,
                title: t.common.error_generic,
                retryLabel: t.common.retry,
                onRetry: _load,
              ),
            if (_loading)
              const SbSkeleton(kind: SbSkeletonKind.list, count: 4),
            if (!_loading && _cursor != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SbButton(
                  qaKey: SettingsKeys.auditMore,
                  label: t.settings.audit.more,
                  kind: SbButtonKind.outline,
                  expanded: true,
                  onPressed: _load,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
