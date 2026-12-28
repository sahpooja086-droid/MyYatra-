import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_directory.dart';
import '../models/journey_dna.dart';
import '../models/journey_record_model.dart';
import '../models/recommendation_filters.dart';
import '../models/travel_habits_model.dart';

/// Merge explicit choices without writing either source or counting duplicates.
/// Only completed records with an unambiguous district name or ID count as visits.
Set<String> completedDistricts(Iterable<JourneyRecordModel> records) {
  final names = {
    for (final d in NepalDistrictDirectory.districts) ...{
      d.name.toLowerCase(): d.id,
      d.id: d.id,
    },
  };
  return {
    for (final record in records)
      if (record.status == JourneyRecordStatus.completed)
        ?names[record.destination.trim().toLowerCase()],
  };
}

class SavedTravelPreferences {
  const SavedTravelPreferences._(this.journeyDna, this.recommendations);

  final JourneyDnaPreferences journeyDna;
  final RecommendationFilters recommendations;

  factory SavedTravelPreferences.fromMap(
    Map<String, dynamic>? data, {
    List<String>? profileInterests,
    Map<String, dynamic>? profile,
    Iterable<JourneyRecordModel> journeys = const [],
  }) {
    final values = data ?? const <String, dynamic>{};
    final interests = <String>{};
    for (final raw in [profileInterests ?? profile?['interests'], values['interests']]) {
      if (raw is List) interests.addAll(raw.map(_category).whereType<String>());
    }
    final style = _category(values['travelStyle']);
    final rawSeason = _text(values['season']);
    final origin =
        _text(values['startingDistrictId']) ??
        _text(values['originDistrictId']);
    final budget = TravelHabitsModel.fromMap(values)
        .toRecommendationFilters()
        .budget;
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
        completedDistrictIds: Set.unmodifiable(completedDistricts(journeys)),
      ),
      RecommendationFilters(
        budget: budget.minimumNpr != null || budget.maximumNpr != null
            ? budget
            : RecommendationBudget(minimumNpr: minimum, maximumNpr: maximum),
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
    'religious / spiritual' || 'religious/spiritual' => 'Religious/Spiritual',
    _ => null,
  };
}

/// Each source emits independently. Wait for the first value from all four
/// so a partial result never replaces an owner's saved DNA at startup.
Stream<SavedTravelPreferences> resolvePreferences({
  required Stream<Map<String, dynamic>?> profile,
  required Stream<Map<String, dynamic>?> habits,
  required Stream<List<JourneyRecordModel>> trips,
  required Stream<List<JourneyRecordModel>> treks,
}) => Stream.multi((output) {
  Map<String, dynamic>? user, saved;
  List<JourneyRecordModel> first = [], second = [];
  final ready = <int>{};
  var done = 0;
  void emit(int index) {
    ready.add(index);
    if (ready.length == 4) {
      output.add(
        SavedTravelPreferences.fromMap(
          saved,
          profile: user,
          journeys: [...first, ...second],
        ),
      );
    }
  }

  void finish() {
    if (++done == 4) output.close();
  }

  final subscriptions = [
    profile.listen(
      (value) {
        user = value;
        emit(0);
      },
      onError: output.addError,
      onDone: finish,
    ),
    habits.listen(
      (value) {
        saved = value;
        emit(1);
      },
      onError: output.addError,
      onDone: finish,
    ),
    trips.listen(
      (value) {
        first = value;
        emit(2);
      },
      onError: output.addError,
      onDone: finish,
    ),
    treks.listen(
      (value) {
        second = value;
        emit(3);
      },
      onError: output.addError,
      onDone: finish,
    ),
  ];
  output.onCancel = () async {
    await Future.wait(subscriptions.map((s) => s.cancel()));
  };
});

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
    final user = FirebaseFirestore.instanceFor(app: _auth.app)
        .doc('users/$_uid');
    Stream<List<JourneyRecordModel>> completed(
      String collection,
      JourneyRecordType type,
    ) => user
        .collection(collection)
        .where('status', isEqualTo: 'completed')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((d) => JourneyRecordModel.fromFirestore(d, type: type))
              .toList(),
        )
        .transform(
          StreamTransformer<
            List<JourneyRecordModel>,
            List<JourneyRecordModel>
          >.fromHandlers(
            // Forward cancellation immediately. One-shot insights must not wait
            // for a second Firestore event when cancelling their first read.
            handleError: (Object error, StackTrace stack, sink) {
              if (error is FirebaseException &&
                  error.code == 'permission-denied' &&
                  _isOwner) {
                // Existing cloud rules can deny journeys until rollout.
                sink.add(const []);
              } else {
                sink.addError(error, stack);
              }
            },
          ),
        );

    return resolvePreferences(
      profile: user.snapshots().map((d) => d.data()),
      habits: user
          .collection('travelHabits')
          .doc('current')
          .snapshots()
          .map((d) => d.data()),
      trips: completed('trips', JourneyRecordType.trip),
      treks: completed('treks', JourneyRecordType.trek),
    ).where((_) => _isOwner);
  }
}
