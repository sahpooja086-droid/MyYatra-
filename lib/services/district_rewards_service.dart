import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_directory.dart';
import '../models/district_visit_model.dart';

/// Runtime switches are centralized so rewards can be remotely/configurably
/// gated later without changing reward logic or screen code.
class DistrictRewardFeatures {
  DistrictRewardFeatures._();

  static bool milestones = true;
  static bool challengeProgress = true;
  static bool challengeAwards = true;
  static bool badgeCollection = true;
}

class DistrictBadge {
  const DistrictBadge({required this.id, required this.title, required this.description});

  final String id;
  final String title;
  final String description;

  Map<String, dynamic> toMap() => {
    'title': title,
    'description': description,
    'earnedAt': FieldValue.serverTimestamp(),
  };
}

class DistrictRewardsService {
  DistrictRewardsService({required FirebaseAuth auth, required FirebaseFirestore firestore})
    : _auth = auth, _firestore = firestore;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _badges {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Please sign in to view rewards.');
    return _firestore.collection('users').doc(uid).collection('districtBadges');
  }

  Stream<List<DistrictBadge>> watchBadges() => _badges.snapshots().map((snapshot) => [
    for (final doc in snapshot.docs)
      DistrictBadge(id: doc.id, title: (doc.data()['title'] as String?) ?? doc.id,
        description: (doc.data()['description'] as String?) ?? ''),
  ]);

  Future<List<DistrictBadge>> awardForVisits(Iterable<DistrictVisitModel> visits) async {
    final visitList = visits.toList(growable: false);
    final unique = visitList.map((visit) => visit.districtId).toSet()
      .where((id) => NepalDistrictDirectory.byId(id) != null).toSet();
    final earned = <DistrictBadge>[];
    final candidates = DistrictRewardFeatures.milestones ? <DistrictBadge>[
      const DistrictBadge(id: 'first-district', title: 'First Steps', description: 'Visited your first district.'),
      for (final milestone in [5, 10, 25, 50, 77])
        DistrictBadge(id: 'districts-$milestone', title: '$milestone Districts', description: 'Visited $milestone districts.'),
    ] : const <DistrictBadge>[];
    for (final badge in candidates) {
      final threshold = badge.id == 'first-district' ? 1 : int.parse(badge.id.split('-').last);
      if (unique.length < threshold) continue;
      final ref = _badges.doc(badge.id);
      final wasNew = await _firestore.runTransaction<bool>((transaction) async {
        final snapshot = await transaction.get(ref);
        if (snapshot.exists) return false;
        transaction.set(ref, badge.toMap());
        return true;
      });
      if (wasNew) earned.add(badge);
    }
    if (DistrictRewardFeatures.challengeAwards) {
      final provinces = <String, Set<String>>{};
      for (final id in unique) {
        final district = NepalDistrictDirectory.byId(id)!;
        provinces.putIfAbsent(district.province, () => <String>{}).add(id);
      }
      const challengeBadges = <DistrictBadge, String>{
        DistrictBadge(id: 'bagmati-explorer', title: 'Bagmati Explorer',
          description: 'Visited 3 districts in Bagmati Province.'): 'Bagmati',
        DistrictBadge(id: 'gandaki-trail', title: 'Gandaki Trail',
          description: 'Visited 3 districts in Gandaki Province.'): 'Gandaki',
        DistrictBadge(id: 'koshi-discovery', title: 'Koshi Discovery',
          description: 'Visited 3 districts in Koshi Province.'): 'Koshi',
      };
      for (final entry in challengeBadges.entries) {
        if ((provinces[entry.value]?.length ?? 0) >= 3) {
          final badge = entry.key;
          final ref = _badges.doc(badge.id);
          final wasNew = await _firestore.runTransaction<bool>((transaction) async {
            final snapshot = await transaction.get(ref);
            if (snapshot.exists) return false;
            transaction.set(ref, badge.toMap());
            return true;
          });
          if (wasNew) earned.add(badge);
        }
      }
      if (provinces.length >= 3) {
        const badge = DistrictBadge(id: 'province-hopper', title: 'Province Hopper',
          description: 'Visited districts in 3 different provinces.');
        final ref = _badges.doc(badge.id);
        final wasNew = await _firestore.runTransaction<bool>((transaction) async {
          final snapshot = await transaction.get(ref);
          if (snapshot.exists) return false;
          transaction.set(ref, badge.toMap());
          return true;
        });
        if (wasNew) earned.add(badge);
      }
    }
    return earned;
  }
}
