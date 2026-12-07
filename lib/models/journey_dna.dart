import '../data/nepal_district_directory.dart';
import 'district_model.dart';

enum JourneyDnaBasis { insufficientData, preferencesOnly, travelHistory }

/// An in-memory result the dashboard and the DNA Chart can both render.
class JourneyDna {
  JourneyDna._(Map<String, int> scores, this.basis, this.leadingCategory)
    : scores = Map.unmodifiable(scores);

  /// All six catalog categories, in catalog order. Scores are points.
  final Map<String, int> scores;
  final JourneyDnaBasis basis;
  final String? leadingCategory;

  String? get travelerType => switch (leadingCategory) {
    'Nature' => 'Nature Explorer',
    'Adventure' => 'Adventure Explorer',
    'Culture' => 'Cultural Explorer',
    'Historical' => 'History Explorer',
    'Food' => 'Food Explorer',
    'Religious/Spiritual' => 'Spiritual Explorer',
    _ => basis == JourneyDnaBasis.insufficientData ? null : 'Mixed Traveler',
  };

  /// Day 1 scoring: an interest contributes 3 points, an explicit habit
  /// category 2, each visited district category 1, and each activity 2.
  /// A leader must exceed the runner-up by at least 2 points.
  factory JourneyDna.score({
    JourneyDnaPreferences preferences = const JourneyDnaPreferences(),
    Set<String> visitedDistrictIds = const {},
    Iterable<DistrictModel> districts = const [],
    Iterable<String> activityCategories = const [],
  }) {
    final scores = {
      for (final category in NepalDistrictDirectory.experienceCategories)
        category: 0,
    };
    bool add(Iterable<String> categories, int points) {
      var hasEvidence = false;
      for (final category in categories) {
        final previous = scores[category];
        if (previous == null) continue;
        scores[category] = previous + points;
        hasEvidence = true;
      }
      return hasEvidence;
    }

    final hasInterests = add(preferences.interests, 3);
    final hasHabits = add(preferences.habitCategories, 2);
    final hasActivities = add(activityCategories, 2);
    final districtCategories = <String, Set<String>>{};
    for (final district in districts) {
      if (visitedDistrictIds.contains(district.id) &&
          NepalDistrictDirectory.byId(district.id) != null) {
        districtCategories
            .putIfAbsent(district.id, () => <String>{})
            .addAll(district.experienceTypes);
      }
    }
    var hasDistricts = false;
    for (final categories in districtCategories.values) {
      if (add(categories, 1)) hasDistricts = true;
    }

    final basis = hasActivities || hasDistricts
        ? JourneyDnaBasis.travelHistory
        : hasInterests || hasHabits
        ? JourneyDnaBasis.preferencesOnly
        : JourneyDnaBasis.insufficientData;
    final ranked = scores.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final first = ranked[0];
    final leader = first.value - ranked[1].value >= 2 ? first.key : null;
    return JourneyDna._(scores, basis, leader);
  }
}

/// Supply confirmed category selections once the shared preferences contract
/// is available. Profile demographics and generic habits do not imply interests.
class JourneyDnaPreferences {
  const JourneyDnaPreferences({
    this.interests = const {},
    this.habitCategories = const {},
  });

  final Set<String> interests;
  final Set<String> habitCategories;
}
