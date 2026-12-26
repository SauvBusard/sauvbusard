import '../reference/territory.dart' show Territory;

enum AccountStatus {
  pending,
  active,
  rejected,
  suspended;

  static AccountStatus parse(String? value) => AccountStatus.values.firstWhere(
        (s) => s.name == value,
        orElse: () => AccountStatus.active,
      );
}

int gradeRankOf(String role) => switch (role) {
      'admin' => 4,
      'data_manager' => 3,
      'confirmed_observer' || 'coordinator' => 2,
      _ => 1,
    };

class Me {
  const Me({
    required this.id,
    required this.pseudonym,
    required this.displayName,
    required this.role,
    required this.locale,
    required this.createdAt,
    required this.coordinatorSectorIds,
    required this.acceptedPrivacyPolicyVersion,
    required this.consentRequired,
    this.status = AccountStatus.active,
    this.statusReason,
    this.totpEnabled = false,
    this.mfaSession = false,
    this.recoveryCodesRemaining = 0,
    this.deletionDueAt,
    this.pendingApprovals,
    this.openReports,
    this.acceptedTermsVersion,
    this.termsRequired = false,
    this.membershipCard = const MembershipCard.notRequired(),
    this.staff = false,
    this.homeCommune,
    this.nationalVolunteerId,
    this.firstName,
    this.lastName,
    this.email,
  });

  factory Me.fromJson(Map<String, dynamic> json) => Me(
        id: json['id'] as String,
        pseudonym: json['pseudonym'] as String? ?? '',
        displayName: json['display_name'] as String?,
        role: json['role'] as String? ?? 'observer',
        locale: json['locale'] as String? ?? 'fr',
        createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
        coordinatorSectorIds: [
          for (final id in (json['coordinator_sector_ids'] as List<dynamic>? ?? const []))
            id as String,
        ],
        acceptedPrivacyPolicyVersion:
            json['accepted_privacy_policy_version'] as String?,
        consentRequired: json['consent_required'] as bool? ?? false,
        status: AccountStatus.parse(json['status'] as String?),
        statusReason: json['status_reason'] as String?,
        totpEnabled: json['totp_enabled'] as bool? ?? false,
        mfaSession: json['mfa_session'] as bool? ?? false,
        recoveryCodesRemaining:
            (json['recovery_codes_remaining'] as num?)?.toInt() ?? 0,
        deletionDueAt: DateTime.tryParse(json['deletion_due_at'] as String? ?? ''),
        pendingApprovals: (json['pending_approvals'] as num?)?.toInt(),
        openReports: (json['open_reports'] as num?)?.toInt(),
        acceptedTermsVersion: json['accepted_terms_version'] as String?,
        termsRequired: json['terms_required'] as bool? ?? false,
        membershipCard: MembershipCard.fromJson(
          json['membership_card'] as Map<String, dynamic>?,
        ),
        staff: json['staff'] as bool? ?? false,
        homeCommune: HomeCommune.tryParse(json['home_commune']),
        nationalVolunteerId: json['national_volunteer_id'] as String?,
        firstName: json['first_name'] as String?,
        lastName: json['last_name'] as String?,
        email: json['email'] as String?,
      );

  final String id;
  final String pseudonym;
  final String? displayName;
  final String role;
  final String locale;
  final DateTime? createdAt;
  final List<String> coordinatorSectorIds;
  final String? acceptedPrivacyPolicyVersion;
  final bool consentRequired;
  final AccountStatus status;
  final String? statusReason;
  final bool totpEnabled;
  final bool mfaSession;
  final int recoveryCodesRemaining;
  final DateTime? deletionDueAt;
  final int? pendingApprovals;
  final int? openReports;
  final String? acceptedTermsVersion;
  final bool termsRequired;
  final MembershipCard membershipCard;
  final bool staff;
  final HomeCommune? homeCommune;
  final String? nationalVolunteerId;
  final String? firstName;
  final String? lastName;
  final String? email;

  int get gradeRank => gradeRankOf(role);
  bool get isAdmin => role == 'admin';
  bool get isDataManager => gradeRank >= 3;
  bool get isContentManager => isDataManager && mfaSession;
  bool get isSectorResponsible =>
      gradeRank >= 2 && coordinatorSectorIds.isNotEmpty;
  bool get isPending => status == AccountStatus.pending || isRejected;
  bool get isRejected => status == AccountStatus.rejected;
  bool get deletionPending => deletionDueAt != null;

  Me copyWith({
    bool? consentRequired,
    String? acceptedPrivacyPolicyVersion,
    bool? termsRequired,
    String? acceptedTermsVersion,
    bool? totpEnabled,
    int? recoveryCodesRemaining,
    DateTime? deletionDueAt,
    bool clearDeletion = false,
    MembershipCard? membershipCard,
    HomeCommune? homeCommune,
    bool clearHomeCommune = false,
  }) =>
      Me(
        id: id,
        pseudonym: pseudonym,
        displayName: displayName,
        role: role,
        locale: locale,
        createdAt: createdAt,
        coordinatorSectorIds: coordinatorSectorIds,
        acceptedPrivacyPolicyVersion:
            acceptedPrivacyPolicyVersion ?? this.acceptedPrivacyPolicyVersion,
        consentRequired: consentRequired ?? this.consentRequired,
        status: status,
        statusReason: statusReason,
        totpEnabled: totpEnabled ?? this.totpEnabled,
        mfaSession: mfaSession,
        recoveryCodesRemaining:
            recoveryCodesRemaining ?? this.recoveryCodesRemaining,
        deletionDueAt: clearDeletion ? null : (deletionDueAt ?? this.deletionDueAt),
        pendingApprovals: pendingApprovals,
        openReports: openReports,
        acceptedTermsVersion: acceptedTermsVersion ?? this.acceptedTermsVersion,
        termsRequired: termsRequired ?? this.termsRequired,
        membershipCard: membershipCard ?? this.membershipCard,
        staff: staff,
        homeCommune: clearHomeCommune ? null : (homeCommune ?? this.homeCommune),
        nationalVolunteerId: nationalVolunteerId,
        firstName: firstName,
        lastName: lastName,
        email: email,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'pseudonym': pseudonym,
        'display_name': displayName,
        'role': role,
        'locale': locale,
        'created_at': createdAt?.toUtc().toIso8601String(),
        'coordinator_sector_ids': coordinatorSectorIds,
        'accepted_privacy_policy_version': acceptedPrivacyPolicyVersion,
        'consent_required': consentRequired,
        'status': status.name,
        'status_reason': statusReason,
        'totp_enabled': totpEnabled,
        'mfa_session': mfaSession,
        'recovery_codes_remaining': recoveryCodesRemaining,
        'deletion_due_at': deletionDueAt?.toUtc().toIso8601String(),
        'pending_approvals': pendingApprovals,
        'open_reports': openReports,
        'accepted_terms_version': acceptedTermsVersion,
        'terms_required': termsRequired,
        'membership_card': membershipCard.toJson(),
        'staff': staff,
        'home_commune': homeCommune?.toJson(),
        'national_volunteer_id': nationalVolunteerId,
        'first_name': firstName,
        'last_name': lastName,
        'email': email,
      };
}

class HomeCommune {
  const HomeCommune({
    required this.insee,
    required this.name,
    required this.lat,
    required this.lon,
  });

  static HomeCommune? tryParse(Object? json) {
    if (json is! Map<String, dynamic>) return null;
    final insee = json['insee'] as String?;
    final name = json['name'] as String?;
    final lat = (json['lat'] as num?)?.toDouble();
    final lon = (json['lon'] as num?)?.toDouble();
    if (insee == null || name == null || lat == null || lon == null) return null;
    return HomeCommune(insee: insee, name: name, lat: lat, lon: lon);
  }

  final String insee;
  final String name;
  final double lat;
  final double lon;

  Map<String, dynamic> toJson() => {
        'insee': insee,
        'name': name,
        'lat': lat,
        'lon': lon,
      };
}

enum MembershipCardState {
  notRequired('not_required'),
  missing('missing'),
  submitted('submitted'),
  verified('verified'),
  requested('requested');

  const MembershipCardState(this.wire);

  final String wire;

  static MembershipCardState parse(String? value) => values.firstWhere(
        (s) => s.wire == value,
        orElse: () => MembershipCardState.notRequired,
      );
}

class MembershipCard {
  const MembershipCard({
    required this.state,
    this.submittedAt,
    this.resubmitReason,
    this.requestedAt,
    this.verifiedAt,
  });

  const MembershipCard.notRequired() : this(state: MembershipCardState.notRequired);

  factory MembershipCard.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const MembershipCard.notRequired();
    return MembershipCard(
      state: MembershipCardState.parse(json['state'] as String?),
      submittedAt: DateTime.tryParse(json['submitted_at'] as String? ?? ''),
      resubmitReason: json['resubmit_reason'] as String?,
      requestedAt: DateTime.tryParse(json['requested_at'] as String? ?? ''),
      verifiedAt: DateTime.tryParse(json['verified_at'] as String? ?? ''),
    );
  }

  final MembershipCardState state;
  final DateTime? submittedAt;
  final String? resubmitReason;
  final DateTime? requestedAt;
  final DateTime? verifiedAt;

  bool get isRequired => state != MembershipCardState.notRequired;

  Map<String, dynamic> toJson() => {
        'state': state.wire,
        'submitted_at': submittedAt?.toUtc().toIso8601String(),
        'resubmit_reason': resubmitReason,
        'requested_at': requestedAt?.toUtc().toIso8601String(),
        'verified_at': verifiedAt?.toUtc().toIso8601String(),
      };
}

class MembershipCardPolicy {
  const MembershipCardPolicy({
    this.required = false,
    this.maxBytes = 1572864,
    this.maxLongSide = 2048,
    this.minShortSide = 64,
  });

  factory MembershipCardPolicy.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const MembershipCardPolicy();
    return MembershipCardPolicy(
      required: json['required'] as bool? ?? false,
      maxBytes: (json['max_bytes'] as num?)?.toInt() ?? 1572864,
      maxLongSide: (json['max_long_side'] as num?)?.toInt() ?? 2048,
      minShortSide: (json['min_short_side'] as num?)?.toInt() ?? 64,
    );
  }

  final bool required;
  final int maxBytes;
  final int maxLongSide;
  final int minShortSide;
}

class TokenPair {
  const TokenPair({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresIn,
    this.user,
  });

  factory TokenPair.fromJson(Map<String, dynamic> json) => TokenPair(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
        expiresIn: (json['expires_in'] as num?)?.toInt() ?? 900,
        user: json['user'] == null
            ? null
            : Me.fromJson(json['user'] as Map<String, dynamic>),
      );

  final String accessToken;
  final String refreshToken;
  final int expiresIn;
  final Me? user;
}

sealed class LoginOutcome {
  const LoginOutcome();

  factory LoginOutcome.fromJson(Map<String, dynamic> json) =>
      json['mfa_required'] == true
          ? MfaRequired(json['mfa_token'] as String)
          : LoggedIn(TokenPair.fromJson(json));
}

class LoggedIn extends LoginOutcome {
  const LoggedIn(this.pair);

  final TokenPair pair;
}

class MfaRequired extends LoginOutcome {
  const MfaRequired(this.token);

  final String token;
}

class TotpSetup {
  const TotpSetup({required this.secret, required this.otpauthUri});

  factory TotpSetup.fromJson(Map<String, dynamic> json) => TotpSetup(
        secret: json['secret'] as String,
        otpauthUri: json['otpauth_uri'] as String,
      );

  final String secret;
  final String otpauthUri;
}

class SecurityEvent {
  const SecurityEvent({
    required this.kind,
    required this.at,
    required this.byAdmin,
    this.reason,
    this.role,
  });

  factory SecurityEvent.fromJson(Map<String, dynamic> json) => SecurityEvent(
        kind: json['kind'] as String? ?? '',
        at: DateTime.tryParse(json['at'] as String? ?? '') ?? DateTime.now(),
        byAdmin: json['by_admin'] as bool? ?? false,
        reason: json['reason'] as String?,
        role: json['role'] as String?,
      );

  final String kind;
  final DateTime at;
  final bool byAdmin;
  final String? reason;
  final String? role;
}

class BlockedUser {
  const BlockedUser({required this.userId, required this.pseudonym});

  factory BlockedUser.fromJson(Map<String, dynamic> json) => BlockedUser(
        userId: json['user_id'] as String,
        pseudonym: json['pseudonym'] as String?,
      );

  final String userId;
  final String? pseudonym;
}

class MyReport {
  const MyReport({
    required this.id,
    required this.targetType,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.comment,
    this.resolvedAt,
  });

  factory MyReport.fromJson(Map<String, dynamic> json) => MyReport(
        id: json['id'] as String,
        targetType: json['target_type'] as String,
        reason: json['reason'] as String,
        status: json['status'] as String,
        comment: json['comment'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String).toUtc(),
        resolvedAt: DateTime.tryParse(json['resolved_at'] as String? ?? '')?.toUtc(),
      );

  final String id;
  final String targetType;
  final String reason;
  final String status;
  final String? comment;
  final DateTime createdAt;
  final DateTime? resolvedAt;
}

class MyReportPage {
  const MyReportPage({required this.items, required this.nextCursor});

  factory MyReportPage.fromJson(Map<String, dynamic> json) => MyReportPage(
        items: [
          for (final raw in (json['items'] as List<dynamic>? ?? const []))
            MyReport.fromJson(raw as Map<String, dynamic>),
        ],
        nextCursor: json['next_cursor'] as String?,
      );

  final List<MyReport> items;
  final String? nextCursor;
}

class Reference {
  const Reference({
    required this.privacyPolicyVersion,
    required this.termsVersion,
    required this.registrationOpen,
    required this.accountDeletionGraceDays,
    required this.dataController,
    required this.privacyContactEmail,
    this.supportContact = '',
    required this.nestStatusTransitions,
    required this.departements,
    required this.raw,
    this.territory = Territory.fallback,
    this.membershipCard = const MembershipCardPolicy(),
  });

  factory Reference.fromJson(Map<String, dynamic> json) {
    final transitions = <String, List<String>>{};
    final rawTransitions = json['nest_status_transitions'];
    if (rawTransitions is Map<String, dynamic>) {
      rawTransitions.forEach((key, value) {
        transitions[key] = [for (final v in value as List<dynamic>) v as String];
      });
    }
    return Reference(
      privacyPolicyVersion: json['privacy_policy_version'] as String? ?? '',
      termsVersion: json['terms_version'] as String? ?? '',
      registrationOpen: json['registration_open'] as bool? ?? true,
      accountDeletionGraceDays:
          (json['account_deletion_grace_days'] as num?)?.toInt() ?? 28,
      dataController: json['data_controller'] as String? ?? '',
      privacyContactEmail: json['privacy_contact_email'] as String? ?? '',
      supportContact: json['support_contact'] as String? ?? '',
      nestStatusTransitions: transitions,
      departements: [
        for (final d in (json['departements'] as List<dynamic>? ?? const []))
          Departement.fromJson(d as Map<String, dynamic>),
      ],
      raw: json,
      territory: Territory.fromJson(json['territory']),
      membershipCard: MembershipCardPolicy.fromJson(
        json['membership_card'] as Map<String, dynamic>?,
      ),
    );
  }

  final MembershipCardPolicy membershipCard;
  final String privacyPolicyVersion;
  final String termsVersion;
  final bool registrationOpen;
  final int accountDeletionGraceDays;
  final String dataController;
  final String privacyContactEmail;
  final String supportContact;
  final Map<String, List<String>> nestStatusTransitions;
  final List<Departement> departements;
  final Map<String, dynamic> raw;
  final Territory territory;
}

class Departement {
  const Departement({
    required this.code,
    required this.name,
    required this.regionCode,
    required this.regionName,
  });

  factory Departement.fromJson(Map<String, dynamic> json) => Departement(
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        regionCode: json['region_code'] as String? ?? '',
        regionName: json['region_name'] as String? ?? '',
      );

  final String code;
  final String name;
  final String regionCode;
  final String regionName;
}

class ApiPhoto {
  const ApiPhoto({
    required this.id,
    required this.width,
    required this.height,
    required this.bytes,
    required this.urlThumb,
    required this.urlFull,
  });

  factory ApiPhoto.fromJson(Map<String, dynamic> json) => ApiPhoto(
        id: json['id'] as String,
        width: (json['width'] as num?)?.toInt() ?? 0,
        height: (json['height'] as num?)?.toInt() ?? 0,
        bytes: (json['bytes'] as num?)?.toInt() ?? 0,
        urlThumb: json['url_thumb'] as String? ?? '',
        urlFull: json['url_full'] as String? ?? '',
      );

  final String id;
  final int width;
  final int height;
  final int bytes;
  final String urlThumb;
  final String urlFull;
}

class ApiVideo {
  const ApiVideo({
    required this.id,
    required this.status,
    required this.bytes,
    required this.receivedBytes,
    required this.width,
    required this.height,
    required this.durationMs,
    required this.createdAt,
    required this.readyAt,
    required this.urlPoster,
    required this.urlPosterThumb,
    required this.contentUrl,
    required this.contentUrlExpiresAt,
    this.observationId,
    this.nestId,
  });

  factory ApiVideo.fromJson(Map<String, dynamic> json) => ApiVideo(
    id: json['id'] as String,
    observationId: json['observation_id'] as String?,
    nestId: json['nest_id'] as String?,
    status: json['status'] as String? ?? 'uploading',
    bytes: (json['bytes'] as num?)?.toInt() ?? 0,
    receivedBytes: (json['received_bytes'] as num?)?.toInt() ?? 0,
    width: (json['width'] as num?)?.toInt(),
    height: (json['height'] as num?)?.toInt(),
    durationMs: (json['duration_ms'] as num?)?.toInt(),
    createdAt: DateTime.tryParse(json['created_at'] as String? ?? ''),
    readyAt: DateTime.tryParse(json['ready_at'] as String? ?? ''),
    urlPoster: json['url_poster'] as String?,
    urlPosterThumb: json['url_poster_thumb'] as String?,
    contentUrl: json['content_url'] as String?,
    contentUrlExpiresAt: DateTime.tryParse(
      json['content_url_expires_at'] as String? ?? '',
    ),
  );

  final String id;
  final String? observationId;
  final String? nestId;
  final String status;
  final int bytes;
  final int receivedBytes;
  final int? width;
  final int? height;
  final int? durationMs;
  final DateTime? createdAt;
  final DateTime? readyAt;
  final String? urlPoster;
  final String? urlPosterThumb;
  final String? contentUrl;
  final DateTime? contentUrlExpiresAt;

  bool get isReady => status == 'ready';
}

enum TrashType {
  observation('observation'),
  nest('nest'),
  nestVisit('nest_visit'),
  nestChick('nest_chick'),
  photo('photo'),
  video('video'),
  fieldDay('field_day');

  const TrashType(this.wire);

  final String wire;

  static TrashType? parse(String? value) {
    for (final type in values) {
      if (type.wire == value) return type;
    }
    return null;
  }
}

class TrashItem {
  const TrashItem({
    required this.type,
    required this.id,
    required this.label,
    required this.deletedAt,
    required this.purgeAt,
    this.parentType,
    this.parentId,
    this.bytes,
    this.urlThumb,
  });

  static TrashItem? tryParse(Map<String, dynamic> json) {
    final type = TrashType.parse(json['type'] as String?);
    final deletedAt = DateTime.tryParse(json['deleted_at'] as String? ?? '');
    final purgeAt = DateTime.tryParse(json['purge_at'] as String? ?? '');
    if (type == null || deletedAt == null || purgeAt == null) return null;
    return TrashItem(
      type: type,
      id: json['id'] as String,
      label: json['label'] as String? ?? '',
      deletedAt: deletedAt.toUtc(),
      purgeAt: purgeAt.toUtc(),
      parentType: TrashType.parse(json['parent_type'] as String?),
      parentId: json['parent_id'] as String?,
      bytes: (json['bytes'] as num?)?.toInt(),
      urlThumb: json['url_thumb'] as String?,
    );
  }

  final TrashType type;
  final String id;
  final String label;
  final DateTime deletedAt;
  final DateTime purgeAt;
  final TrashType? parentType;
  final String? parentId;
  final int? bytes;
  final String? urlThumb;

  int daysLeft(DateTime now) {
    final left = purgeAt.difference(now.toUtc());
    if (left.isNegative) return 0;
    return (left.inMinutes / Duration.minutesPerDay).ceil();
  }
}

class TrashPage {
  const TrashPage({required this.items, required this.nextCursor});

  factory TrashPage.fromJson(Map<String, dynamic> json) => TrashPage(
    items: [
      for (final raw in (json['items'] as List<dynamic>? ?? const []))
        ?TrashItem.tryParse(raw as Map<String, dynamic>),
    ],
    nextCursor: json['next_cursor'] as String?,
  );

  final List<TrashItem> items;
  final String? nextCursor;
}
