import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_directory.dart';
import '../models/province_progress_model.dart';
import '../models/visit_model.dart';
import 'personal_travel_service.dart';

/// Builds province-level travel progress from the signed-in user's private
/// `users/{uid}/visits` collection.
///
/// Counts are always derived from saved visit records and de-duplicated per
/// canonical district, so repeated visits to the same district never inflate
/// progress. Every call to [watchProvinceProgress] re-reads the live Firestore
/// stream, so adding, editing, or removing a visit updates province colours
/// automatically.
class RegionalProgressService {
  RegionalProgressService({
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    Stream<List<VisitModel>> Function()? watchVisits,
  }) : _watchVisits =
           watchVisits ??
           _firestoreWatch(
             firestore ?? FirebaseFirestore.instance,
             auth ?? FirebaseAuth.instance,
           );

  final Stream<List<VisitModel>> Function() _watchVisits;

  Stream<List<ProvinceProgress>> watchProvinceProgress() {
    return _watchVisits().map(calculate).handleError(_mapError);
  }

  /// Province progress for all seven provinces, in canonical order.
  static List<ProvinceProgress> calculate(Iterable<VisitModel> visits) {
    final visitedIds = visitedDistrictIds(visits);
    return [
      for (final province in NepalDistrictDirectory.provinces)
        ProvinceProgress.fromDistrictIds(
          province: province,
          districts: [
            for (final district in NepalDistrictDirectory.districts)
              if (district.province == province) district,
          ],
          visitedIds: visitedIds,
        ),
    ];
  }

  /// Canonical district IDs covered by the given visits (unique set).
  static Set<String> visitedDistrictIds(Iterable<VisitModel> visits) {
    final ids = <String>{};
    for (final visit in visits) {
      final district = resolveDistrict(visit);
      if (district != null) ids.add(district.id);
    }
    return ids;
  }

  static NepalDistrict? resolveDistrict(VisitModel visit) {
    final byId = NepalDistrictDirectory.byId(visit.districtId);
    if (byId != null) return byId;
    final id = visit.districtId.trim();
    if (id.isNotEmpty) {
      final byName = NepalDistrictDirectory.byName(id);
      if (byName != null) return byName;
    }
    final name = visit.districtName;
    if (name != null && name.trim().isNotEmpty) {
      return NepalDistrictDirectory.byName(name);
    }
    return null;
  }

  static Stream<List<VisitModel>> Function() _firestoreWatch(
    FirebaseFirestore firestore,
    FirebaseAuth auth,
  ) {
    return () {
      final uid = auth.currentUser?.uid;
      if (uid == null || uid.isEmpty) {
        return Stream<List<VisitModel>>.error(
          const PersonalTravelException('Please sign in again.'),
        );
      }
      return firestore
          .collection('users')
          .doc(uid)
          .collection('visits')
          .snapshots()
          .map(
            (snapshot) => snapshot.docs
                .map(VisitModel.fromFirestore)
                .toList(growable: false),
          )
          .handleError(_mapError);
    };
  }

  static Never _mapError(Object error) {
    if (error is FirebaseException) {
      throw PersonalTravelException(_messageFor(error));
    }
    throw error;
  }

  static String _messageFor(FirebaseException error) {
    switch (error.code) {
      case 'permission-denied':
        return 'Your district visits are not available to the current account.';
      case 'unavailable':
      case 'network-request-failed':
      case 'deadline-exceeded':
        return 'Could not reach your district visits. Check your connection.';
      default:
        return 'Your district visits could not be loaded. Please try again.';
    }
  }
}
