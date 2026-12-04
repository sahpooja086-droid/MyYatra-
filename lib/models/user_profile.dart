class UserProfile {
  const UserProfile({
    required this.uid,
    required this.fullName,
    required this.email,
    this.ageRange,
    this.occupation,
    this.travelCompanions = const [],
  });

  final String uid;
  final String fullName;
  final String email;
  final String? ageRange;
  final String? occupation;
  final List<String> travelCompanions;

  factory UserProfile.fromFirestore(String uid, Map<String, dynamic> data) {
    return UserProfile(
      uid: uid,
      fullName: data['fullName'] as String? ?? '',
      email: data['email'] as String? ?? '',
      ageRange: data['ageRange'] as String?,
      occupation: data['occupation'] as String?,
      travelCompanions: (data['travelCompanions'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
    );
  }

  UserProfile copyWith({
    String? fullName,
    String? ageRange,
    String? occupation,
    List<String>? travelCompanions,
  }) {
    return UserProfile(
      uid: uid,
      fullName: fullName ?? this.fullName,
      email: email,
      ageRange: ageRange ?? this.ageRange,
      occupation: occupation ?? this.occupation,
      travelCompanions: travelCompanions ?? this.travelCompanions,
    );
  }

  bool sameRecommendationPreferences(UserProfile other) =>
      ageRange == other.ageRange &&
      occupation == other.occupation &&
      _sameValues(travelCompanions, other.travelCompanions);

  static bool _sameValues(List<String> left, List<String> right) {
    if (left.length != right.length) return false;
    final remaining = [...right];
    for (final value in left) {
      if (!remaining.remove(value)) return false;
    }
    return remaining.isEmpty;
  }
}
