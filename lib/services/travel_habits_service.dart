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

  /// Updates only the planner-owned preference fields while preserving the
  /// rest of the existing `travelHabits/current` document.
  Future<void> savePlannerPreferences(TravelHabitsModel preferences) {
    return _run(() async {
      final uid = _uid;
      final minimum = preferences.budgetMinimumNpr;
      final maximum = preferences.budgetMaximumNpr;
      if ((minimum != null && (minimum < 0 || minimum > 100000000)) ||
          (maximum != null && (maximum < 0 || maximum > 100000000)) ||
          (minimum != null && maximum != null && minimum > maximum)) {
        throw const PersonalTravelException('Check the budget range.');
      }
      final origin = preferences.startingDistrictId;
      if (origin != null &&
          (origin.length > 64 ||
              !RegExp(r'^[a-z]+(-[a-z]+)*$').hasMatch(origin))) {
        throw const PersonalTravelException(
          'Choose a valid starting district.',
        );
      }
      final document = _documentFor(uid);
      await _firestore.runTransaction<void>((transaction) async {
        final snapshot = await transaction.get(document);
        if (_uid != uid) {
          throw StateError('The signed-in account changed. Please try again.');
        }
        if (!snapshot.exists) {
          throw const PersonalTravelException(
            'Save your travel habits once before saving planner preferences.',
          );
        }
        final merged = <String, dynamic>{...?snapshot.data()};
        merged.remove('startingDistrictId');
        merged.remove('distance');
        merged.remove('season');
        merged.remove('budgetMinimumNpr');
        merged.remove('budgetMaximumNpr');
        if (origin != null && origin.isNotEmpty) {
          merged['startingDistrictId'] = origin;
        }
        if (preferences.distance != null &&
            preferences.distance!.trim().isNotEmpty) {
          merged['distance'] = preferences.distance;
        }
        if (preferences.season != null &&
            preferences.season!.trim().isNotEmpty) {
          merged['season'] = preferences.season;
        }
        if (minimum != null) merged['budgetMinimumNpr'] = minimum;
        if (maximum != null) merged['budgetMaximumNpr'] = maximum;
        merged['updatedAt'] = FieldValue.serverTimestamp();
        transaction.set(document, merged);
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
