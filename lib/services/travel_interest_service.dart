import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart' show supportedTravelInterests;
import 'insights_service.dart';
import 'user_profile_service.dart';

const travelInterestCategories = supportedTravelInterests;

abstract interface class TravelInterestService {
  Future<List<String>> loadInterests();

  Future<void> saveInterests(Iterable<String> interests);
}

class FirestoreTravelInterestService implements TravelInterestService {
  FirestoreTravelInterestService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance,
       _profile = UserProfileService(
         auth: auth ?? FirebaseAuth.instance,
         firestore: firestore ?? FirebaseFirestore.instance,
       );

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final UserProfileService _profile;

  @override
  Future<List<String>> loadInterests() async {
    try {
      return await _profile.loadInterests();
    } on FirebaseException catch (error) {
      throw TravelInterestException(_messageFor(error));
    }
  }

  @override
  Future<void> saveInterests(Iterable<String> interests) async {
    try {
      await _profile.saveInterests(interests);
      TravelProfileSync.instance.request(auth: _auth, firestore: _firestore);
    } on FirebaseException catch (error) {
      throw TravelInterestException(_messageFor(error));
    }
  }

  String _messageFor(FirebaseException error) {
    return switch (error.code) {
      'permission-denied' => 'Firestore rules denied access to this profile. Check the signed-in account and profile rules.',
      'unavailable' || 'network-request-failed' || 'deadline-exceeded' =>
        'Could not reach your travel interests. Check your connection.',
      _ => 'Your travel interests could not be saved. Please try again.',
    };
  }
}

class TravelInterestException implements Exception {
  const TravelInterestException(this.message);

  final String message;

  @override
  String toString() => message;
}
