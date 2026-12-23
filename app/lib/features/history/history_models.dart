enum HistoryEntity {
  observation('observations'),
  nest('nests');

  const HistoryEntity(this.collection);

  final String collection;
}

class FieldChange {
  const FieldChange({
    required this.field,
    required this.label,
    required this.beforeText,
    required this.afterText,
  });

  factory FieldChange.fromJson(Map<String, dynamic> json) => FieldChange(
    field: json['field'] as String? ?? '',
    label: json['label'] as String? ?? '',
    beforeText: json['before_text'] as String? ?? '',
    afterText: json['after_text'] as String? ?? '',
  );

  final String field;
  final String label;
  final String beforeText;
  final String afterText;
}

class ContentVersion {
  const ContentVersion({
    required this.version,
    required this.kind,
    required this.label,
    required this.summary,
    required this.createdAt,
    required this.actorPseudonym,
    required this.via,
    required this.reason,
    required this.changes,
  });

  factory ContentVersion.fromJson(Map<String, dynamic> json) => ContentVersion(
    version: (json['version'] as num).toInt(),
    kind: json['kind'] as String? ?? 'update',
    label: json['label'] as String? ?? '',
    summary: json['summary'] as String? ?? '',
    createdAt:
        DateTime.tryParse(json['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    actorPseudonym: json['actor_pseudonym'] as String?,
    via: json['via'] as String? ?? 'system',
    reason: json['reason'] as String?,
    changes: [
      for (final c in (json['changes'] as List<dynamic>? ?? const []))
        FieldChange.fromJson(c as Map<String, dynamic>),
    ],
  );

  final int version;
  final String kind;
  final String label;
  final String summary;
  final DateTime createdAt;
  final String? actorPseudonym;
  final String via;
  final String? reason;
  final List<FieldChange> changes;
}

class VersionList {
  const VersionList({required this.items, required this.currentVersion});

  factory VersionList.fromJson(dynamic data) {
    final json = data as Map<String, dynamic>;
    final items = [
      for (final i in (json['items'] as List<dynamic>? ?? const []))
        ContentVersion.fromJson(i as Map<String, dynamic>),
    ]..sort((a, b) => b.version.compareTo(a.version));
    return VersionList(
      items: items,
      currentVersion: (json['current_version'] as num?)?.toInt(),
    );
  }

  final List<ContentVersion> items;
  final int? currentVersion;
}
