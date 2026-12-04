import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/planning_preferences.dart';

/// Stores the traveler's trip-planning filters under their private account.
class PlanningPreferencesService {
  PlanningPreferencesService({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
  }) : _auth = auth,
       _firestore = firestore {
    if (auth.app.name != firestore.app.name ||
        auth.app.options.projectId != firestore.app.options.projectId) {
      throw ArgumentError(
        'Planning requires Auth and Firestore from the same app.',
      );
    }
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  Stream<PlanningPreferences?> watch() {
    final uid = _requireUid();
    return _document(uid).snapshots().map(
      (snapshot) =>
          snapshot.exists ? PlanningPreferences.fromMap(snapshot.data()) : null,
    );
  }

  /// Replaces the saved values in one write so old filters never linger.
  Future<void> save(PlanningPreferences preferences) async {
    final uid = _requireUid();
    PlanningPreferences.assertValid(preferences);
    await _document(uid).set(preferences.toFirestore());
  }

  DocumentReference<Map<String, dynamic>> _document(String uid) =>
      _firestore.doc('users/$uid/preferences/planning');

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to save trip preferences.');
    return uid;
  }
}
