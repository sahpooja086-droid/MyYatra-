import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_directory.dart';
import '../models/place_model.dart';
import '../models/visit_model.dart';
import 'district_service.dart';
import 'insights_service.dart';
import 'place_service.dart';

/// Shares the published catalog and the existing owner-private visit collection.
class TravelerDistrictCatalog {
  TravelerDistrictCatalog({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    this.allowVisitWrites = false,
    this.recommendations,
  }) : _auth = auth,
       _firestore = firestore,
       districts = DistrictService(
         repository: FirestoreDistrictRepository(firestore: firestore),
       ),
       places = PlaceService(
         repository: FirestorePlaceRepository(firestore: firestore),
       ) {
    if (auth.app.name != firestore.app.name ||
        auth.app.options.projectId != firestore.app.options.projectId) {
      throw ArgumentError(
        'District catalog Auth and Firestore must share an app.',
      );
    }
    if (allowVisitWrites &&
        firestore.app.options.projectId != 'myyatra-8ebf0' &&
        (!RegExp(r'^demo-myyatra(?:-[a-z0-9-]+)?$')
                .hasMatch(firestore.app.options.projectId) ||
            firestore.settings.sslEnabled != false ||
            !RegExp(r'^(127\.0\.0\.1|localhost|10\.0\.2\.2|::1|\[::1\]):\d+$')
                .hasMatch(firestore.settings.host ?? ''))) {
      throw ArgumentError(
        'District visit writes require MyYatra Firebase or the local demo.',
      );
    }
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final DistrictService districts;
  final PlaceService places;
  final bool allowVisitWrites;
  final Stream<Set<String>> Function()? recommendations;

  Stream<String?> watchProfileName() async* {
    final uid = _requireUid();
    yield* _firestore.doc('users/$uid').snapshots().map((snapshot) {
      final data = snapshot.data();
      for (final field in ['fullName', 'displayName']) {
        final name = data?[field];
        if (name is String && name.trim().isNotEmpty && !name.contains('@')) {
          return name.trim();
        }
      }
      return null;
    });
  }

  Stream<Set<String>> watchVisitedIds() async* {
    final uid = _requireUid();
    yield* _firestore
        .collection('users/$uid/visits')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((document) => document.data()['districtId'])
              .whereType<String>()
              .where((id) => NepalDistrictDirectory.byId(id) != null)
              .toSet(),
        );
  }

  Stream<List<VisitModel>> watchVisits() async* {
    final uid = _requireUid();
    yield* _firestore
        .collection('users/$uid/visits')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map(VisitModel.fromFirestore).toList(),
        );
  }

  Future<void> recordPlaceVisit({
    required String districtId,
    required String placeId,
    required DateTime visitedAt,
    required int rating,
  }) async {
    if (!allowVisitWrites) {
      throw StateError('Place visit recording is unavailable.');
    }
    final uid = _requireUid();
    if (NepalDistrictDirectory.byId(districtId) == null ||
        !placeId.startsWith('$districtId--') ||
        placeId.contains('/') ||
        rating < 1 ||
        rating > 5) {
      throw ArgumentError('Select a place in this district and a rating.');
    }
    final destination = _firestore.collection('places').doc(placeId);
    final record = _firestore.collection('users/$uid/visits').doc();
    await _firestore.runTransaction<void>((transaction) async {
      final snapshot = await transaction.get(destination);
      if (_requireUid() != uid) throw StateError('The signed-in user changed.');
      final place = PlaceModel.fromFirestore(snapshot);
      if (!snapshot.exists ||
          place.districtId != districtId ||
          place.name.trim().isEmpty ||
          place.name.length > 120) {
        throw const PlaceServiceException(
          'This place is no longer available. Choose another place.',
        );
      }
      final visit = VisitModel.forPlace(
        id: record.id,
        place: place,
        visitedAt: visitedAt,
        rating: rating,
      );
      transaction.set(record, visit.toFirestore());
    });
    TravelProfileSync.instance.request();
  }

  Future<void> markVisited(String districtId) async {
    if (!allowVisitWrites) {
      throw StateError('District visit recording is unavailable.');
    }
    final uid = _requireUid();
    final district = NepalDistrictDirectory.byId(districtId);
    if (district == null) throw ArgumentError('Select a canonical district.');
    final visit = VisitModel.districtOnly(district);
    final visits = _firestore.collection('users/$uid/visits');
    final document = visits.doc(visit.id);
    try {
      final existing = await visits
          .where('districtId', isEqualTo: districtId)
          .limit(1)
          .get(const GetOptions(source: Source.server));
      if (_requireUid() != uid) {
        throw StateError('The signed-in user changed.');
      }
      if (existing.docs.isNotEmpty) return;
      await _firestore.runTransaction<void>((transaction) async {
        final saved = await transaction.get(document);
        if (_requireUid() != uid) {
          throw StateError('The signed-in user changed.');
        }
        if (!saved.exists) transaction.set(document, visit.toFirestore());
      });
    } on FirebaseException catch (error) {
      if (error.code != 'permission-denied' || _auth.currentUser?.uid != uid) {
        rethrow;
      }
      final saved = await document.get(const GetOptions(source: Source.server));
      if (_auth.currentUser?.uid != uid || !saved.exists) rethrow;
    }
    TravelProfileSync.instance.request();
  }

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to view your district visits.');
    return uid;
  }
}
