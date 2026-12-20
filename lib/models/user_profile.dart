const supportedTravelInterests = <String>[
  'Nature',
  'Adventure',
  'Culture',
  'Food',
  'Historical',
  'Religious / Spiritual',
];

class UserProfile {
  const UserProfile({
    required this.uid,
    required this.fullName,
    required this.email,
    this.ageRange,
    this.occupation,
    this.travelCompanions = const [],
    this.location,
    this.travellerType,
    this.photoUrl,
    this.interests = const [],
  });

  final String uid;
  final String fullName;
  final String email;
  final String? ageRange;
  final String? occupation;
  final List<String> travelCompanions;
  final String? location;
  final String? travellerType;
  final String? photoUrl;
  final List<String> interests;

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
      location: _profileLocation(data),
      travellerType: _optionalText(data, const [
        'travellerType',
        'travelerType',
      ]),
      photoUrl: _optionalText(data, const [
        'photoUrl',
        'photoURL',
        'profilePhotoUrl',
        'profilePictureUrl',
      ]),
      interests: _travelInterests(data['interests']),
    );
  }

  UserProfile copyWith({
    String? fullName,
    String? ageRange,
    String? occupation,
    List<String>? travelCompanions,
    List<String>? interests,
  }) {
    return UserProfile(
      uid: uid,
      fullName: fullName ?? this.fullName,
      email: email,
      ageRange: ageRange ?? this.ageRange,
      occupation: occupation ?? this.occupation,
      travelCompanions: travelCompanions ?? this.travelCompanions,
      location: location,
      travellerType: travellerType,
      photoUrl: photoUrl,
      interests: interests ?? this.interests,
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

List<String> _travelInterests(Object? value) {
  if (value is! List) return const [];
  final selected = value.whereType<String>().toSet();
  return List.unmodifiable(supportedTravelInterests.where(selected.contains));
}

String? _profileLocation(Map<String, dynamic> data) {
  final direct = _optionalText(data, const ['location', 'city', 'homeCity']);
  if (direct != null) return direct;
  final location = data['location'];
  if (location is Map) {
    for (final key in const ['city', 'district', 'name', 'province']) {
      final value = location[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
  }
  return null;
}

String? _optionalText(Map<String, dynamic> data, List<String> keys) {
  for (final key in keys) {
    final value = data[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}
