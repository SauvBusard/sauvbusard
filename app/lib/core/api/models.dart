class Me {
  const Me({
    required this.id,
    required this.email,
    required this.pseudonym,
    required this.displayName,
    required this.role,
    required this.locale,
    required this.createdAt,
    required this.coordinatorSectorIds,
    required this.acceptedPrivacyPolicyVersion,
    required this.consentRequired,
  });

  factory Me.fromJson(Map<String, dynamic> json) => Me(
        id: json['id'] as String,
        email: json['email'] as String? ?? '',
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
      );

  final String id;
  final String email;
  final String pseudonym;
  final String? displayName;
  final String role;
  final String locale;
  final DateTime? createdAt;
  final List<String> coordinatorSectorIds;
  final String? acceptedPrivacyPolicyVersion;
  final bool consentRequired;

  bool get isCoordinator => role == 'coordinator' || role == 'admin';
  bool get isAdmin => role == 'admin';

  Me copyWith({bool? consentRequired, String? acceptedPrivacyPolicyVersion}) => Me(
        id: id,
        email: email,
        pseudonym: pseudonym,
        displayName: displayName,
        role: role,
        locale: locale,
        createdAt: createdAt,
        coordinatorSectorIds: coordinatorSectorIds,
        acceptedPrivacyPolicyVersion:
            acceptedPrivacyPolicyVersion ?? this.acceptedPrivacyPolicyVersion,
        consentRequired: consentRequired ?? this.consentRequired,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'pseudonym': pseudonym,
        'display_name': displayName,
        'role': role,
        'locale': locale,
        'created_at': createdAt?.toUtc().toIso8601String(),
        'coordinator_sector_ids': coordinatorSectorIds,
        'accepted_privacy_policy_version': acceptedPrivacyPolicyVersion,
        'consent_required': consentRequired,
      };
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

class Reference {
  const Reference({
    required this.privacyPolicyVersion,
    required this.dataController,
    required this.privacyContactEmail,
    required this.blurGridM,
    required this.nestStatusTransitions,
    required this.departements,
    required this.raw,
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
      dataController: json['data_controller'] as String? ?? '',
      privacyContactEmail: json['privacy_contact_email'] as String? ?? '',
      blurGridM: (json['blur_grid_m'] as num?)?.toInt() ?? 5000,
      nestStatusTransitions: transitions,
      departements: [
        for (final d in (json['departements'] as List<dynamic>? ?? const []))
          Departement.fromJson(d as Map<String, dynamic>),
      ],
      raw: json,
    );
  }

  final String privacyPolicyVersion;
  final String dataController;
  final String privacyContactEmail;
  final int blurGridM;
  final Map<String, List<String>> nestStatusTransitions;
  final List<Departement> departements;
  final Map<String, dynamic> raw;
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
