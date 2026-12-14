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

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw const PersonalTravelException('Please sign in again.');
    }
    return uid;
  }

  DocumentReference<Map<String, dynamic>> get _document => _firestore
      .collection('users')
      .doc(_uid)
      .collection('travelHabits')
      .doc('current');

  @override
  Future<TravelHabitsModel?> load() {
    return _run(() async {
      final snapshot = await _document.get();
      if (!snapshot.exists) return null;
      return TravelHabitsModel.fromMap(snapshot.data());
    });
  }

  @override
  Future<void> save(TravelHabitsModel habits) {
    return _run(() async {
      await _document.set(habits.toFirestore());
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
