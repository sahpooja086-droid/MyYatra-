import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

const travelInterestCategories = <String>[
  'Nature',
  'Adventure',
  'Culture',
  'Food',
  'Historical',
  'Religious / Spiritual',
];

abstract interface class TravelInterestService {
  Future<List<String>> loadInterests();

  Future<void> saveInterests(Iterable<String> interests);
}

class FirestoreTravelInterestService implements TravelInterestService {
  FirestoreTravelInterestService({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) : _auth = auth ?? FirebaseAuth.instance,
       _firestore = firestore ?? FirebaseFirestore.instance {
    if (_auth.app.name != _firestore.app.name ||
        _auth.app.options.projectId != _firestore.app.options.projectId) {
      throw ArgumentError(
        'Interest Auth and Firestore must share a Firebase app.',
      );
    }
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  @override
  Future<List<String>> loadInterests() async {
    final uid = _requireUid();
    try {
      final snapshot = await _profile(uid)
          .get(const GetOptions(source: Source.server));
      if (!snapshot.exists) {
        throw StateError('Your profile could not be found. Please try again.');
      }
      if (_requireUid() != uid) {
        throw StateError('The signed-in account changed. Please try again.');
      }
      final saved = snapshot.data()?['interests'];
      if (saved is! List) return const [];
      final savedSet = saved.whereType<String>().toSet();
      return List.unmodifiable(
        travelInterestCategories.where(savedSet.contains),
      );
    } on FirebaseException catch (error) {
      throw TravelInterestException(_messageFor(error));
    }
  }

  @override
  Future<void> saveInterests(Iterable<String> interests) async {
    final uid = _requireUid();
    final requested = interests.toSet();
    if (requested.isEmpty ||
        requested.any(
          (interest) => !travelInterestCategories.contains(interest),
        )) {
      throw ArgumentError('Choose one or more valid travel interests.');
    }
    final selected = travelInterestCategories
        .where(requested.contains)
        .toList(growable: false);
    try {
      final reference = _profile(uid);
      final snapshot = await reference.get(
        const GetOptions(source: Source.server),
      );
      if (!snapshot.exists) {
        throw StateError('Your profile could not be found. Please try again.');
      }
      if (_requireUid() != uid) {
        throw StateError('The signed-in account changed. Please try again.');
      }
      await reference.update({'interests': selected});
    } on FirebaseException catch (error) {
      throw TravelInterestException(_messageFor(error));
    }
  }

  DocumentReference<Map<String, dynamic>> _profile(String uid) =>
      _firestore.collection('users').doc(uid);

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw StateError('Please sign in again.');
    }
    return uid;
  }

  String _messageFor(FirebaseException error) {
    return switch (error.code) {
      'permission-denied' =>
        'Your travel interests are not available to this account.',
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
