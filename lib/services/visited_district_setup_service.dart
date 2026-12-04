import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_directory.dart';
import '../models/visit_model.dart';

class VisitedDistrictSetupService {
  VisitedDistrictSetupService({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  }) : _auth = auth,
       _firestore = firestore {
    if (auth.app.name != firestore.app.name ||
        auth.app.options.projectId != firestore.app.options.projectId) {
      throw ArgumentError(
        'Setup requires Auth and Firestore from the same app.',
      );
    }
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<bool> watchCompletion() async* {
    final uid = _requireUid();
    yield* _completion(uid).snapshots().map((snapshot) => snapshot.exists);
  }

  Future<void> complete(Iterable<String> districtIds) async {
    final uid = _requireUid();
    final visits = <String, VisitModel>{};
    for (final id in districtIds) {
      final district = NepalDistrictDirectory.byId(id);
      if (district == null || visits.containsKey(id)) {
        throw ArgumentError('Select unique canonical districts.');
      }
      visits[id] = VisitModel.districtOnly(district);
    }

    final marker = _completion(uid);
    final records = _firestore.collection('users/$uid/visits');
    try {
      await _firestore.runTransaction<void>((transaction) async {
        if (_requireUid() != uid) {
          throw StateError('The signed-in user changed.');
        }
        if ((await transaction.get(marker)).exists) return;
        final history = visits.isEmpty
            ? const <String>{}
            : (await records.get(const GetOptions(source: Source.server))).docs
                  .map((record) => record.data()['districtId'])
                  .whereType<String>()
                  .toSet();
        // Both entry points use the same document ID. Transaction reads keep
        // a concurrent District Page save from being overwritten.
        final missing = await Future.wait(
          visits.values
              .where((visit) => !history.contains(visit.districtId))
              .map((visit) async {
                final record = records.doc(visit.id);
                final saved = await transaction.get(record);
                return (record, visit, saved.exists);
              }),
        );
        if (_requireUid() != uid) {
          throw StateError('The signed-in user changed.');
        }

        for (final (record, visit, exists) in missing) {
          if (!exists) transaction.set(record, visit.toFirestore());
        }
        transaction.set(marker, {'completedAt': FieldValue.serverTimestamp()});
      });
    } on FirebaseException catch (error) {
      // Create-only rules may reject the losing commit before the SDK retries.
      // Accept it only if the same account has a verified server marker.
      if (error.code != 'permission-denied' || _auth.currentUser?.uid != uid) {
        rethrow;
      }
      final saved = await marker.get(const GetOptions(source: Source.server));
      if (_auth.currentUser?.uid != uid || !saved.exists) rethrow;
    }
  }

  DocumentReference<Map<String, dynamic>> _completion(String uid) =>
      _firestore.doc('users/$uid/onboarding/visitedDistricts');

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to finish your setup.');
    return uid;
  }
}
