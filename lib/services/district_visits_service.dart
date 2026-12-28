import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/district_visit_model.dart';
import 'personal_travel_service.dart';

/// Tracks which districts the signed-in user has marked as visited.
///
/// Each visited district is stored as a document under
/// `users/{uid}/districtVisits/{districtId}`, using the stable district slug as
/// the document ID. That keeps the map, the list, and Firestore in sync, and
/// scopes every read/write to the authenticated owner.
abstract interface class DistrictVisitsService {
  Stream<Map<String, DistrictVisitModel>> watchVisits();

  Future<Map<String, DistrictVisitModel>> getVisits();

  Future<void> saveVisit(DistrictVisitModel visit);

  Future<void> removeVisit(String districtId);
}

class FirestoreDistrictVisitsService implements DistrictVisitsService {
  FirestoreDistrictVisitsService({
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

  CollectionReference<Map<String, dynamic>> get _collection => _firestore
      .collection('users')
      .doc(_uid)
      .collection('districtVisits');

  @override
  Stream<Map<String, DistrictVisitModel>> watchVisits() {
    return _collection
        .snapshots()
        .map(
          (snapshot) => {
            for (final doc in snapshot.docs)
              doc.id: DistrictVisitModel.fromFirestore(doc),
          },
        )
        .handleError(_mapError);
  }

  @override
  Future<Map<String, DistrictVisitModel>> getVisits() async {
    final snapshot = await _collection.get();
    return {for (final doc in snapshot.docs) doc.id: DistrictVisitModel.fromFirestore(doc)};
  }

  @override
  Future<void> saveVisit(DistrictVisitModel visit) {
    return _run(() async {
      await _collection.doc(visit.districtId).set(visit.toFirestore());
    });
  }

  @override
  Future<void> removeVisit(String districtId) {
    return _run(() async {
      await _collection.doc(districtId).delete();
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

  Never _mapError(Object error) {
    if (error is FirebaseException) {
      throw PersonalTravelException(_messageFor(error));
    }
    throw error;
  }

  String _messageFor(FirebaseException error) {
    switch (error.code) {
      case 'permission-denied':
        return 'Your district visits are not available to the current account.';
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'Could not reach your district visits. Check your connection.';
      default:
        return 'Your district visits could not be updated. Please try again.';
    }
  }
}
