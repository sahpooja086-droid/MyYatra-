import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/travel_habits_model.dart';
import 'personal_travel_service.dart';

/// Reads and writes the user's travel habits under `users/{uid}/travelHabits`.
abstract interface class TravelHabitsService {
  Future<TravelHabitsModel?> load();

  Future<void> save(TravelHabitsModel habits);
}

/// Firestore-backed implementation scoped to the signed-in owner.
class FirestoreTravelHabitsService implements TravelHabitsService {
  FirestoreTravelHabitsService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
  }) : _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;

  FirebaseFirestore get firestore => _firestore;
  FirebaseAuth get auth => _auth;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw const PersonalTravelException('Please sign in again.');
    }
    return uid;
  }

  DocumentReference<Map<String, dynamic>> _documentFor(String uid) =>
      _firestore.doc('users/$uid/travelHabits/current');

  DocumentReference<Map<String, dynamic>> _profileFor(String uid) =>
      _firestore.doc('users/$uid');

  @override
  Future<TravelHabitsModel?> load() {
    return _run(() async {
      final uid = _uid;
      final snapshots = await Future.wait([
        _documentFor(uid).get(),
        _profileFor(uid).get(),
      ]);
      if (_uid != uid) {
        throw StateError('The signed-in account changed. Please try again.');
      }
      final habits = snapshots[0];
      final profile = snapshots[1];
      final data = <String, dynamic>{...?habits.data()};
      final profileData = profile.data();
      if (profileData != null && profileData.containsKey('interests')) {
        data['interests'] = profileData['interests'];
      }
      if (!habits.exists && !data.containsKey('interests')) return null;
      return TravelHabitsModel.fromMap(data);
    });
  }

  @override
  Future<void> save(TravelHabitsModel habits) {
    return _run(() async {
      final uid = _uid;
      final data = habits.toFirestore();
      final interests = data['interests'] as List<String>;
      if (interests.isEmpty) {
        throw PersonalTravelException(
          'Choose at least one travel interest to save your preferences.',
        );
      }
      final profile = _profileFor(uid);
      final document = _documentFor(uid);
      await _firestore.runTransaction<void>((transaction) async {
        final profileSnapshot = await transaction.get(profile);
        if (!profileSnapshot.exists) {
          throw PersonalTravelException(
            'Your profile could not be found. Please contact support.',
          );
        }
        if (_uid != uid) {
          throw StateError('The signed-in account changed. Please try again.');
        }
        transaction.update(profile, {'interests': interests});
        transaction.set(document, data);
      });
    });
  }

  Future<T> _run<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PersonalTravelException {
      rethrow;
    } on FirebaseException catch (error) {
      throw PersonalTravelException(_messageFor(error));
    }
  }

  String _messageFor(FirebaseException error) {
    switch (error.code) {
      case 'permission-denied':
        return 'Your travel habits are not available to the current account.';
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'Could not reach your travel habits. Check your connection.';
      default:
        return 'Your travel habits could not be saved. Please try again.';
    }
  }
}
