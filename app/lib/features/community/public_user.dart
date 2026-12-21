class PublicUser {
  const PublicUser({
    required this.id,
    required this.pseudonym,
    required this.displayName,
    required this.role,
    required this.memberSince,
    required this.observationCount,
    required this.nestCount,
    required this.votesUpReceived,
    required this.votesDownReceived,
    required this.endorsementCount,
    required this.reputation,
    required this.reputationLevel,
    required this.endorsedByMe,
  });

  factory PublicUser.fromJson(Map<String, dynamic> json) {
    int intOf(String key) => (json[key] as num?)?.toInt() ?? 0;
    return PublicUser(
      id: json['id'] as String,
      pseudonym: json['pseudonym'] as String? ?? '',
      displayName: json['display_name'] as String?,
      role: json['role'] as String? ?? 'observer',
      memberSince: json['member_since'] as String? ?? '',
      observationCount: intOf('observation_count'),
      nestCount: intOf('nest_count'),
      votesUpReceived: intOf('votes_up_received'),
      votesDownReceived: intOf('votes_down_received'),
      endorsementCount: intOf('endorsement_count'),
      reputation: intOf('reputation'),
      reputationLevel: json['reputation_level'] as String? ?? 'new',
      endorsedByMe: json['endorsed_by_me'] as bool? ?? false,
    );
  }

  final String id;
  final String pseudonym;
  final String? displayName;
  final String role;
  final String memberSince;
  final int observationCount;
  final int nestCount;
  final int votesUpReceived;
  final int votesDownReceived;
  final int endorsementCount;
  final int reputation;
  final String reputationLevel;
  final bool endorsedByMe;

  String get memberSinceLabel {
    final parts = memberSince.split('-');
    return parts.length == 2 ? '${parts[1]}/${parts[0]}' : memberSince;
  }
}
