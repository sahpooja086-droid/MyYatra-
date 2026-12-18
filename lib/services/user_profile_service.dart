import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart';

/// Reads and updates the authenticated traveler's private users/{uid} profile.
class UserProfileService {
  UserProfileService({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  }) : _auth = auth,
       _firestore = firestore {
    if (auth.app.name != firestore.app.name ||
        auth.app.options.projectId != firestore.app.options.projectId) {
      throw ArgumentError(
        'Profile Auth and Firestore must share a Firebase app.',
      );
    }
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Future<UserProfile> loadCurrentProfile() async {
    final uid = _requireUid();
    final snapshot = await _profile(uid)
        .get(const GetOptions(source: Source.server));
    if (!snapshot.exists) {
      throw StateError(
        'Your profile could not be found. Please contact support.',
      );
    }
    return UserProfile.fromFirestore(uid, snapshot.data()!);
  }

  /// Updates only editable profile fields, preserving registration and any
  /// future fields already stored in the same profile document.
  Future<ProfileUpdateResult> save(UserProfile profile) async {
    final uid = _requireUid();
    if (profile.uid != uid) {
      throw StateError('The signed-in account changed. Please try again.');
    }

    final reference = _profile(uid);
    final existing = await reference.get(
      const GetOptions(source: Source.server),
    );
    if (!existing.exists) {
      throw StateError(
        'Your profile could not be found. Please contact support.',
      );
    }
    final oldProfile = UserProfile.fromFirestore(uid, existing.data()!);
    final changes = <String, Object?>{
      'fullName': profile.fullName.trim(),
      'ageRange': profile.ageRange,
      'occupation': profile.occupation,
      'travelCompanions': profile.travelCompanions,
    };

    if (!oldProfile.sameRecommendationPreferences(profile)) {
      // This timestamp is a future backend trigger contract. There is not yet
      // a Journey DNA or recommendation processor in this app to consume it.
      changes['recommendationProfileUpdatedAt'] = FieldValue.serverTimestamp();
    }

    if (_requireUid() != uid) {
      throw StateError('The signed-in account changed. Please try again.');
    }
    await reference.update(changes);
    return ProfileUpdateResult(
      profile: profile,
      recommendationPreferencesChanged: !oldProfile
          .sameRecommendationPreferences(profile),
    );
  }

  Future<List<String>> loadInterests() async =>
      (await loadCurrentProfile()).interests;

  /// Updates only the interest field on the existing authenticated profile.
  /// `update` is intentionally used so a missing profile cannot be recreated
  /// as an incomplete registration document.
  Future<void> saveInterests(Iterable<String> interests) async {
    final uid = _requireUid();
    final requested = interests.toSet();
    if (requested.isEmpty ||
        requested.any(
          (interest) => !supportedTravelInterests.contains(interest),
        )) {
      throw ArgumentError('Choose one or more valid travel interests.');
    }
    final selected = supportedTravelInterests
        .where(requested.contains)
        .toList(growable: false);
    final reference = _profile(uid);
    final existing = await reference.get(
      const GetOptions(source: Source.server),
    );
    if (!existing.exists) {
      throw StateError(
        'Your profile could not be found. Please contact support.',
      );
    }
    if (_requireUid() != uid) {
      throw StateError('The signed-in account changed. Please try again.');
    }
    await reference.update({'interests': selected});
  }

  Future<void> updatePhotoUrl(String photoUrl) async {
    final uid = _requireUid();
    final trimmedUrl = photoUrl.trim();
    if (!_isAllowedPhotoUrl(trimmedUrl, uid)) {
      throw ArgumentError.value(
        photoUrl,
        'photoUrl',
        'Must be HTTPS or the configured local Storage Emulator URL.',
      );
    }
    final reference = _profile(uid);
    final existing = await reference.get(
      const GetOptions(source: Source.server),
    );
    if (!existing.exists) {
      throw StateError(
        'Your profile could not be found. Please contact support.',
      );
    }
    if (_requireUid() != uid) {
      throw StateError('The signed-in account changed. Please try again.');
    }
    await reference.update({'photoUrl': trimmedUrl});
  }

  DocumentReference<Map<String, dynamic>> _profile(String uid) =>
      _firestore.collection('users').doc(uid);

  bool _isAllowedPhotoUrl(String value, String uid) {
    if (value.startsWith('https://')) return true;

    final uri = Uri.tryParse(value);
    if (uri == null ||
        _firestore.app.options.projectId != 'demo-myyatra' ||
        _firestore.settings.sslEnabled != false ||
        _firestore.settings.host != '10.0.2.2:8080' ||
        uri.scheme != 'http' ||
        uri.host != '10.0.2.2' ||
        uri.port != 9199 ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.queryParameters.length != 2 ||
        uri.queryParametersAll.length != 2 ||
        uri.queryParametersAll.values.any((values) => values.length != 1) ||
        uri.queryParameters['alt'] != 'media' ||
        !RegExp(r'^[A-Za-z0-9-]+$').hasMatch(
          uri.queryParameters['token'] ?? '',
        )) {
      return false;
    }

    final objectPrefix =
        '/v0/b/demo-myyatra.appspot.com/o/users%2F$uid%2Fphotos%2F';
    if (!uri.path.startsWith(objectPrefix)) return false;
    final objectName = uri.path.substring(objectPrefix.length);
    return objectName.isNotEmpty &&
        !objectName.contains('/') &&
        !objectName.contains('%');
  }

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to edit your profile.');
    return uid;
  }
}

class ProfileUpdateResult {
  const ProfileUpdateResult({
    required this.profile,
    required this.recommendationPreferencesChanged,
  });

  final UserProfile profile;
  final bool recommendationPreferencesChanged;
}
