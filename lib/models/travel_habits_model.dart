import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/nepal_district_directory.dart';
import 'user_profile.dart' show supportedTravelInterests;
import 'recommendation_filters.dart';

/// The signed-in user's stated travel preferences.
///
/// The document lives at `users/{uid}/travelHabits/current`. The three habit
/// fields are always present; the wider preference fields are optional so that
/// records written before those questions existed still load without error.
class TravelHabitsModel {
  const TravelHabitsModel({
    required this.travelFrequency,
    required this.travelStyle,
    required this.usualCompanions,
    this.interests = const [],
    this.budget,
    this.distance,
    this.season,
    this.budgetMinimumNpr,
    this.budgetMaximumNpr,
    this.startingDistrictId,
  });

  final String travelFrequency;
  final String travelStyle;
  final String usualCompanions;

  /// Selected travel interests such as Nature, Adventure, or Culture.
  final List<String> interests;

  /// Preferred travel budget, for example a budget band or amount.
  final String? budget;

  /// Preferred travel distance band (nearby, medium, or long distance).
  final String? distance;

  /// Preferred travel season (spring, summer, autumn, or winter).
  final String? season;

  /// Optional inclusive numeric budget range in NPR.
  final int? budgetMinimumNpr;
  final int? budgetMaximumNpr;

  /// Canonical district ID the traveller prefers to start from.
  final String? startingDistrictId;

  /// Returns a copy with the planner-owned preference fields replaced.
  TravelHabitsModel replacePlannerPreferences({
    String? startingDistrictId,
    String? distance,
    String? season,
    int? budgetMinimumNpr,
    int? budgetMaximumNpr,
  }) => TravelHabitsModel(
    travelFrequency: travelFrequency,
    travelStyle: travelStyle,
    usualCompanions: usualCompanions,
    interests: interests,
    budget: budget,
    distance: distance,
    season: season,
    budgetMinimumNpr: budgetMinimumNpr,
    budgetMaximumNpr: budgetMaximumNpr,
    startingDistrictId: startingDistrictId,
  );

  /// True when the saved record has at least one meaningful preference value.
  bool get hasSavedPreferences =>
      travelFrequency.trim().isNotEmpty ||
      travelStyle.trim().isNotEmpty ||
      usualCompanions.trim().isNotEmpty ||
      interests.isNotEmpty ||
      _isSet(budget) ||
      _isSet(distance) ||
      _isSet(season) ||
      budgetMinimumNpr != null ||
      budgetMaximumNpr != null ||
      _isSet(startingDistrictId);

  /// Converts the saved fields into the session filter contract used by the
  /// Recommendations screen. Invalid or unsupported values are left inactive.
  RecommendationFilters toRecommendationFilters() {
    final validOrigin =
        startingDistrictId != null &&
        NepalDistrictDirectory.byId(startingDistrictId!) != null;
    final minimum = budgetMinimumNpr;
    final maximum = budgetMaximumNpr;
    final validRange =
        (minimum == null || minimum >= 0) &&
        (maximum == null || maximum >= 0) &&
        (minimum == null || maximum == null || minimum <= maximum);
    return RecommendationFilters(
      budget: validRange
          ? RecommendationBudget(minimumNpr: minimum, maximumNpr: maximum)
          : const RecommendationBudget(),
      distance: validOrigin
          ? switch (distance) {
              'Nearby' => RecommendationDistance.near,
              'Medium distance' => RecommendationDistance.medium,
              'Long distance' => RecommendationDistance.far,
              _ => null,
            }
          : null,
      originDistrictId: validOrigin ? startingDistrictId : null,
      season: switch (season) {
        'Spring' => RecommendationSeason.spring,
        'Summer' => RecommendationSeason.summer,
        'Autumn' => RecommendationSeason.autumn,
        'Winter' => RecommendationSeason.winter,
        _ => null,
      },
      experience: _preferredExperience(),
    );
  }

  String? _preferredExperience() {
    for (final interest in interests) {
      if (interest == 'Religious / Spiritual') return 'Religious/Spiritual';
      if (interest == 'History') return 'Historical';
      if (NepalDistrictDirectory.experienceCategories.contains(interest)) {
        return interest;
      }
    }
    return null;
  }

  factory TravelHabitsModel.fromMap(Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    return TravelHabitsModel(
      travelFrequency: _text(values['travelFrequency']),
      travelStyle: _text(values['travelStyle']),
      usualCompanions: _text(values['usualCompanions']),
      interests: _canonicalInterests(values['interests']),
      budget: _optionalText(values['budget']),
      distance: _optionalText(values['distance']),
      season: _optionalText(values['season']),
      budgetMinimumNpr: _optionalInt(values['budgetMinimumNpr']),
      budgetMaximumNpr: _optionalInt(values['budgetMaximumNpr']),
      startingDistrictId: _optionalText(values['startingDistrictId']),
    );
  }

  Map<String, dynamic> toFirestore() {
    final data = <String, dynamic>{
      'travelFrequency': travelFrequency,
      'travelStyle': travelStyle,
      'usualCompanions': usualCompanions,
      'interests': _canonicalInterests(interests),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (_isSet(budget)) {
      data['budget'] = budget;
    }
    if (_isSet(distance)) {
      data['distance'] = distance;
    }
    if (_isSet(season)) {
      data['season'] = season;
    }
    if (budgetMinimumNpr != null) {
      data['budgetMinimumNpr'] = budgetMinimumNpr;
    }
    if (budgetMaximumNpr != null) {
      data['budgetMaximumNpr'] = budgetMaximumNpr;
    }
    if (_isSet(startingDistrictId)) {
      data['startingDistrictId'] = startingDistrictId;
    }
    return data;
  }

  static bool _isSet(String? value) => value != null && value.trim().isNotEmpty;

  static String _text(Object? value) => value is String ? value : '';

  static int? _optionalInt(Object? value) => value is int ? value : null;

  static String? _optionalText(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value;
  }

  static List<String> _canonicalInterests(Object? value) {
    if (value is! List) return const [];
    final selected = <String>{};
    for (final raw in value.whereType<String>()) {
      final category = switch (raw.trim().toLowerCase()) {
        'history' || 'historical' => 'Historical',
        'religious/spiritual' ||
        'religious / spiritual' => 'Religious / Spiritual',
        'nature' => 'Nature',
        'adventure' => 'Adventure',
        'culture' || 'cultural' => 'Culture',
        'food' => 'Food',
        _ => null,
      };
      if (category != null) selected.add(category);
    }
    return List.unmodifiable(supportedTravelInterests.where(selected.contains));
  }
}
