import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_boundaries.dart';
import '../data/nepal_district_directory.dart';
import '../models/district_model.dart';
import '../models/planning_preferences.dart';
import 'district_service.dart';
import 'planning_preferences_service.dart';
import 'recommendation_engine.dart';

/// Combines saved preferences, the published catalog, and visits into ranked
/// recommendations.
class RecommendationService {
  RecommendationService({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required this.preferences,
    Future<NepalDistrictBoundaries> Function()? loadBoundaries,
  }) : _auth = auth,
       _firestore = firestore,
       _loadBoundaries = loadBoundaries ?? NepalDistrictBoundaries.load,
       _districts = DistrictService(
         repository: FirestoreDistrictRepository(firestore: firestore),
       ) {
    if (auth.app.name != firestore.app.name ||
        auth.app.options.projectId != firestore.app.options.projectId) {
      throw ArgumentError(
        'Recommendations require Auth and Firestore from the same app.',
      );
    }
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final PlanningPreferencesService preferences;
  final Future<NepalDistrictBoundaries> Function() _loadBoundaries;
  final DistrictService _districts;

  Future<NepalDistrictBoundaries>? _boundaries;

  Future<NepalDistrictBoundaries> _load() => _boundaries ??= _loadBoundaries();

  Stream<RecommendationResult> watchResults() {
    return Stream<RecommendationResult>.multi((controller) {
      PlanningPreferences? savedPreferences;
      List<DistrictModel>? districts;
      Set<String>? visited;
      NepalDistrictBoundaries? boundaries;
      final subscriptions = <StreamSubscription<dynamic>>[];

      void emit() {
        if (controller.isClosed ||
            savedPreferences == null ||
            districts == null ||
            visited == null ||
            boundaries == null) {
          return;
        }
        controller.add(
          RecommendationEngine.recommend(
            preferences: savedPreferences!,
            districts: districts!,
            visitedDistrictIds: visited!,
            centerOf: boundaries!.centerOf,
          ),
        );
      }

      void reportError(Object error, StackTrace stackTrace) {
        if (!controller.isClosed) controller.addError(error, stackTrace);
      }

      subscriptions.add(
        preferences.watch().listen((value) {
          savedPreferences = value;
          emit();
        }, onError: reportError),
      );
      subscriptions.add(
        _districts.getDistricts().listen((value) {
          districts = value;
          emit();
        }, onError: reportError),
      );
      subscriptions.add(
        _watchVisited().listen((value) {
          visited = value;
          emit();
        }, onError: reportError),
      );
      _load().then((value) {
        boundaries = value;
        emit();
      }, onError: reportError);

      controller.onCancel = () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      };
    });
  }

  Stream<Set<String>> watchIds() => watchResults().map(
    (result) => result.items.map((item) => item.district.id).toSet(),
  );

  Stream<Set<String>> _watchVisited() {
    final uid = _requireUid();
    return _firestore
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

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Sign in to view recommendations.');
    return uid;
  }
}
