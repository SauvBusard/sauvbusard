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
