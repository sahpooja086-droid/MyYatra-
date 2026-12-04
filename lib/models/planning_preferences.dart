import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/nepal_district_directory.dart';

enum TravelDistancePreference {
  near('near', 'Near', 100),
  medium('medium', 'Medium', 250),
  far('far', 'Far', null);

  const TravelDistancePreference(this.value, this.label, this.maxKilometers);

  final String value;
  final String label;

  /// Maximum straight-line distance in kilometres, or `null` for no limit.
  final double? maxKilometers;

  static TravelDistancePreference? tryFromValue(Object? value) {
    for (final preference in values) {
      if (preference.value == value) return preference;
    }
    return null;
  }
}

enum TravelSeasonPreference {
  any('any', 'Any'),
  spring('spring', 'Spring'),
  monsoon('monsoon', 'Monsoon'),
  summer('summer', 'Summer'),
  winter('winter', 'Winter');

  const TravelSeasonPreference(this.value, this.label);

  final String value;
  final String label;

  static TravelSeasonPreference? tryFromValue(Object? value) {
    for (final preference in values) {
      if (preference.value == value) return preference;
    }
    return null;
  }
}

class PlanningPreferencesException implements Exception {
  const PlanningPreferencesException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The traveler's saved trip-planning filters.
class PlanningPreferences {
  const PlanningPreferences({
    required this.budgetMin,
    required this.budgetMax,
    required this.distance,
    required this.season,
    required this.startingDistrictId,
    required this.startingDistrictName,
    this.updatedAt,
  });

  static const int maxBudget = 1000000;

  final int budgetMin;
  final int budgetMax;
  final TravelDistancePreference distance;
  final TravelSeasonPreference season;
  final String startingDistrictId;
  final String startingDistrictName;
  final DateTime? updatedAt;

  /// Returns a user-facing validation message, or `null` when valid.
  static String? validate(PlanningPreferences preferences) {
    if (preferences.budgetMin < 0) {
      return 'The minimum budget cannot be negative.';
    }
    if (preferences.budgetMax > maxBudget) {
      return 'Budgets must stay at or below NPR 1,000,000.';
    }
    if (preferences.budgetMax < preferences.budgetMin) {
      return 'The maximum budget must be greater than or equal to the minimum.';
    }
    final district = NepalDistrictDirectory.byId(
      preferences.startingDistrictId,
    );
    if (district == null ||
        district.name != preferences.startingDistrictName.trim()) {
      return 'Select a starting district from Nepal’s 77 districts.';
    }
    return null;
  }

  static void assertValid(PlanningPreferences preferences) {
    final message = validate(preferences);
    if (message != null) throw PlanningPreferencesException(message);
  }

  factory PlanningPreferences.fromMap(Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    return PlanningPreferences(
      budgetMin: values['budgetMin'] is int ? values['budgetMin'] as int : 0,
      budgetMax: values['budgetMax'] is int ? values['budgetMax'] as int : 0,
      distance:
          TravelDistancePreference.tryFromValue(values['distance']) ??
          TravelDistancePreference.near,
      season:
          TravelSeasonPreference.tryFromValue(values['season']) ??
          TravelSeasonPreference.any,
      startingDistrictId: values['startingDistrictId'] is String
          ? values['startingDistrictId'] as String
          : '',
      startingDistrictName: values['startingDistrictName'] is String
          ? values['startingDistrictName'] as String
          : '',
      updatedAt: switch (values['updatedAt']) {
        Timestamp timestamp => timestamp.toDate(),
        DateTime dateTime => dateTime,
        _ => null,
      },
    );
  }

  /// A full replacement payload. The service writes with `set()` so saving
  /// again replaces the previous values.
  Map<String, dynamic> toFirestore() {
    return {
      'budgetMin': budgetMin,
      'budgetMax': budgetMax,
      'distance': distance.value,
      'season': season.value,
      'startingDistrictId': startingDistrictId,
      'startingDistrictName': startingDistrictName,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  String get budgetLabel =>
      'NPR ${formatNpr(budgetMin)} – ${formatNpr(budgetMax)}';
}

String formatNpr(int amount) {
  final digits = amount.abs().toString();
  final buffer = StringBuffer();
  for (var index = 0; index < digits.length; index++) {
    if (index > 0 && (digits.length - index) % 3 == 0) buffer.write(',');
    buffer.write(digits[index]);
  }
  return '${amount < 0 ? '-' : ''}$buffer';
}
