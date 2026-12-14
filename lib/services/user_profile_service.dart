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

  DocumentReference<Map<String, dynamic>> _profile(String uid) =>
      _firestore.collection('users').doc(uid);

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
