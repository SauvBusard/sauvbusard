import '../../core/api/models.dart';

class AdminCard {
  const AdminCard({
    required this.card,
    required this.verifiedByPseudonym,
    required this.fileStored,
  });

  factory AdminCard.fromJson(Map<String, dynamic>? json) => AdminCard(
    card: MembershipCard.fromJson(json),
    verifiedByPseudonym: json?['verified_by_pseudonym'] as String?,
    fileStored: json?['file_stored'] as bool? ?? false,
  );

  final MembershipCard card;
  final String? verifiedByPseudonym;
  final bool fileStored;

  MembershipCardState get state => card.state;
}

class AdminUser {
  const AdminUser({
    required this.id,
    required this.pseudonym,
    required this.displayName,
    required this.role,
    required this.status,
    required this.statusReason,
    required this.registrationNote,
    required this.createdAt,
    required this.lastSeenAt,
    required this.observationCount,
    required this.nestCount,
    required this.totpEnabled,
    required this.coordinatorSectorIds,
    required this.card,
    this.firstName,
    this.lastName,
    this.email,
    this.resubmittedAt,
  });

  factory AdminUser.fromJson(Map<String, dynamic> json) => AdminUser(
    id: json['id'] as String,
    pseudonym: json['pseudonym'] as String? ?? '',
    displayName: json['display_name'] as String?,
    role: json['role'] as String? ?? 'observer',
    status: AccountStatus.parse(json['status'] as String?),
    statusReason: json['status_reason'] as String?,
    registrationNote: json['registration_note'] as String?,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    lastSeenAt: DateTime.tryParse(json['last_seen_at'] as String? ?? ''),
    observationCount: (json['observation_count'] as num?)?.toInt() ?? 0,
    nestCount: (json['nest_count'] as num?)?.toInt() ?? 0,
    totpEnabled: json['totp_enabled'] as bool? ?? false,
    coordinatorSectorIds: [
      for (final id in (json['coordinator_sector_ids'] as List<dynamic>? ?? const []))
        id as String,
    ],
    card: AdminCard.fromJson(json['membership_card'] as Map<String, dynamic>?),
    firstName: json['first_name'] as String?,
    lastName: json['last_name'] as String?,
    email: json['email'] as String?,
    resubmittedAt: DateTime.tryParse(json['resubmitted_at'] as String? ?? ''),
  );

  final String id;
  final String pseudonym;
  final String? displayName;
  final String role;
  final AccountStatus status;
  final String? statusReason;
  final String? registrationNote;
  final DateTime? createdAt;
  final DateTime? lastSeenAt;
  final int observationCount;
  final int nestCount;
  final bool totpEnabled;
  final List<String> coordinatorSectorIds;
  final AdminCard card;
  final String? firstName;
  final String? lastName;
  final String? email;
  final DateTime? resubmittedAt;

  String? get fullName {
    final name = [firstName, lastName].whereType<String>().where((s) => s.isNotEmpty).join(' ');
    return name.isEmpty ? null : name;
  }

  String? get identityLine {
    final parts = [fullName, email].whereType<String>().where((s) => s.isNotEmpty);
    return parts.isEmpty ? null : parts.join(' · ');
  }

  int waitingDays(DateTime now) {
    final since = createdAt;
    if (since == null) return 0;
    final days = now.difference(since).inDays;
    return days < 0 ? 0 : days;
  }
}

class AdminUserPage {
  const AdminUserPage({required this.items, required this.nextCursor});

  factory AdminUserPage.fromJson(Map<String, dynamic> json) => AdminUserPage(
    items: [
      for (final u in (json['items'] as List<dynamic>? ?? const []))
        AdminUser.fromJson(u as Map<String, dynamic>),
    ],
    nextCursor: json['next_cursor'] as String?,
  );

  final List<AdminUser> items;
  final String? nextCursor;
}

class AdminSector {
  const AdminSector({required this.id, required this.name});

  final String id;
  final String name;
}

bool approvalBlocked(AdminUser user, {required bool cardRequired}) {
  if (!cardRequired) return false;
  if (user.status != AccountStatus.pending && user.status != AccountStatus.rejected) {
    return false;
  }
  return user.card.state == MembershipCardState.missing ||
      user.card.state == MembershipCardState.requested;
}

class AdminReport {
  const AdminReport({
    required this.id,
    required this.reporterPseudonym,
    required this.reason,
    required this.comment,
    required this.createdAt,
  });

  factory AdminReport.fromJson(Map<String, dynamic> json) => AdminReport(
    id: json['id'] as String,
    reporterPseudonym: json['reporter_pseudonym'] as String?,
    reason: json['reason'] as String? ?? 'other',
    comment: json['comment'] as String?,
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
  );

  final String id;
  final String? reporterPseudonym;
  final String reason;
  final String? comment;
  final DateTime? createdAt;
}

class AdminReportGroup {
  const AdminReportGroup({
    required this.targetType,
    required this.targetId,
    required this.targetAuthorId,
    required this.targetAuthorPseudonym,
    required this.targetLabel,
    required this.thumbUrl,
    required this.underReview,
    required this.status,
    required this.openCount,
    required this.firstReportedAt,
    required this.decision,
    required this.resolvedAt,
    required this.reports,
  });

  factory AdminReportGroup.fromJson(Map<String, dynamic> json) => AdminReportGroup(
    targetType: json['target_type'] as String,
    targetId: json['target_id'] as String,
    targetAuthorId: json['target_author_id'] as String?,
    targetAuthorPseudonym: json['target_author_pseudonym'] as String?,
    targetLabel: json['target_label'] as String? ?? '',
    thumbUrl: json['target_url_thumb'] as String?,
    underReview: json['under_review'] as bool? ?? false,
    status: json['status'] as String? ?? 'open',
    openCount: (json['open_count'] as num?)?.toInt() ?? 0,
    firstReportedAt: DateTime.tryParse(json['first_reported_at'] as String? ?? ''),
    decision: json['decision'] as String?,
    resolvedAt: DateTime.tryParse(json['resolved_at'] as String? ?? ''),
    reports: [
      for (final r in (json['reports'] as List<dynamic>? ?? const []))
        AdminReport.fromJson(r as Map<String, dynamic>),
    ],
  );

  final String targetType;
  final String targetId;
  final String? targetAuthorId;
  final String? targetAuthorPseudonym;
  final String targetLabel;
  final String? thumbUrl;
  final bool underReview;
  final String status;
  final int openCount;
  final DateTime? firstReportedAt;
  final String? decision;
  final DateTime? resolvedAt;
  final List<AdminReport> reports;

  bool get isOpen => status == 'open';
  bool get canTrash => isOpen && targetType != 'user';
  bool get canSuspend => isOpen && targetAuthorId != null;
  int get count => isOpen ? openCount : reports.length;

  String get dominantReason {
    final counts = <String, int>{};
    for (final r in reports) {
      counts[r.reason] = (counts[r.reason] ?? 0) + 1;
    }
    var best = 'inappropriate';
    var top = 0;
    counts.forEach((reason, n) {
      if (n > top) {
        best = reason;
        top = n;
      }
    });
    return best;
  }

  int ageHours(DateTime now) {
    final since = firstReportedAt;
    if (since == null) return 0;
    final hours = now.difference(since).inHours;
    return hours < 0 ? 0 : hours;
  }
}

class AdminReportPage {
  const AdminReportPage({required this.items, required this.nextCursor});

  factory AdminReportPage.fromJson(Map<String, dynamic> json) => AdminReportPage(
    items: [
      for (final g in (json['items'] as List<dynamic>? ?? const []))
        AdminReportGroup.fromJson(g as Map<String, dynamic>),
    ],
    nextCursor: json['next_cursor'] as String?,
  );

  final List<AdminReportGroup> items;
  final String? nextCursor;
}
