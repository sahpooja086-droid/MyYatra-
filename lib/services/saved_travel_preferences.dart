import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_directory.dart';
import '../models/journey_dna.dart';
import '../models/recommendation_filters.dart';

/// Read-only interpretation of the owner-scoped travel habits document.
class SavedTravelPreferences {
  const SavedTravelPreferences._(this.journeyDna, this.recommendations);

  final JourneyDnaPreferences journeyDna;
  final RecommendationFilters recommendations;

  factory SavedTravelPreferences.fromMap(
    Map<String, dynamic>? data, {
    List<String>? profileInterests,
  }) {
    final values = data ?? const <String, dynamic>{};
    final interests = <String>{};
    final rawInterests = profileInterests ?? values['interests'];
    if (rawInterests is List) {
      interests.addAll(rawInterests.map(_category).whereType<String>());
    }
    final style = _category(values['travelStyle']);
    final rawSeason = _text(values['season']);
    final origin = _text(
      values['startingDistrictId'] ?? values['originDistrictId'],
    );
    final validOrigin =
        origin != null && NepalDistrictDirectory.byId(origin) != null;
    final minimum = values['budgetMinimumNpr'] is int
        ? values['budgetMinimumNpr'] as int
        : null;
    final maximum = values['budgetMaximumNpr'] is int
        ? values['budgetMaximumNpr'] as int
        : null;
    return SavedTravelPreferences._(
      JourneyDnaPreferences(
        interests: Set.unmodifiable(interests),
        habitCategories: {?style},
      ),
      RecommendationFilters(
        budget: RecommendationBudget(minimumNpr: minimum, maximumNpr: maximum),
        preferredExperiences: interests.isEmpty
            ? {?style}
            : Set.unmodifiable(interests),
        season: switch (rawSeason) {
          'spring' => RecommendationSeason.spring,
          'summer' => RecommendationSeason.summer,
          'autumn' => RecommendationSeason.autumn,
          'winter' => RecommendationSeason.winter,
          _ => null,
        },
        originDistrictId: validOrigin ? origin : null,
        distance: validOrigin
            ? switch (_text(values['distance'])) {
                'nearby' => RecommendationDistance.near,
                'medium distance' => RecommendationDistance.medium,
                'long distance' => RecommendationDistance.far,
                _ => null,
              }
            : null,
      ),
    );
  }

  static String? _text(Object? value) =>
      value is String ? value.trim().toLowerCase() : null;

  static String? _category(Object? value) => switch (_text(value)) {
    'nature' => 'Nature',
    'adventure' => 'Adventure',
    'culture' || 'cultural' => 'Culture',
    'history' || 'historical' => 'Historical',
    'food' => 'Food',
    'religious/spiritual' || 'religious / spiritual' => 'Religious/Spiritual',
    _ => null,
  };
}

class FirestoreSavedTravelPreferences {
  FirestoreSavedTravelPreferences(FirebaseAuth auth, String uid)
    : _auth = auth,
      _uid = uid,
      _document = FirebaseFirestore.instanceFor(app: auth.app)
          .doc('users/$uid/travelHabits/current'),
      _profile = FirebaseFirestore.instanceFor(app: auth.app).doc('users/$uid');

  final FirebaseAuth _auth;
  final String _uid;
  final DocumentReference<Map<String, dynamic>> _document;
  final DocumentReference<Map<String, dynamic>> _profile;

  bool get _isOwner => _auth.currentUser?.uid == _uid;

  Stream<SavedTravelPreferences> watch() {
    if (!_isOwner) return const Stream.empty();
    return Stream.multi((output) {
      Map<String, dynamic>? habits;
      Map<String, dynamic>? profile;
      var hasHabits = false;
      var hasProfile = false;

      void emit() {
        if (!_isOwner || !hasHabits || !hasProfile) return;
        final profileInterests = profile?.containsKey('interests') == true
            ? (profile!['interests'] is List
                  ? (profile!['interests'] as List).whereType<String>().toList()
                  : const <String>[])
            : null;
        output.add(
          SavedTravelPreferences.fromMap(
            habits,
            profileInterests: profileInterests,
          ),
        );
      }

      final habitsSubscription = _document.snapshots().listen((snapshot) {
        habits = snapshot.data();
        hasHabits = true;
        emit();
      }, onError: output.addError);
      final profileSubscription = _profile.snapshots().listen((snapshot) {
        profile = snapshot.data();
        hasProfile = true;
        emit();
      }, onError: output.addError);
      output.onCancel = () async {
        await Future.wait([
          habitsSubscription.cancel(),
          profileSubscription.cancel(),
        ]);
      };
    });
  }
}
