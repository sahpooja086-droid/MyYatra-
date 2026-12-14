import 'package:cloud_firestore/cloud_firestore.dart';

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

  /// True when the saved record has at least one meaningful preference value.
  bool get hasSavedPreferences =>
      travelFrequency.trim().isNotEmpty ||
      travelStyle.trim().isNotEmpty ||
      usualCompanions.trim().isNotEmpty ||
      interests.isNotEmpty ||
      _isSet(budget) ||
      _isSet(distance) ||
      _isSet(season);

  factory TravelHabitsModel.fromMap(Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    return TravelHabitsModel(
      travelFrequency: _text(values['travelFrequency']),
      travelStyle: _text(values['travelStyle']),
      usualCompanions: _text(values['usualCompanions']),
      interests: _stringList(values['interests']),
      budget: _optionalText(values['budget']),
      distance: _optionalText(values['distance']),
      season: _optionalText(values['season']),
    );
  }

  Map<String, dynamic> toFirestore() {
    final data = <String, dynamic>{
      'travelFrequency': travelFrequency,
      'travelStyle': travelStyle,
      'usualCompanions': usualCompanions,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (interests.isNotEmpty) {
      data['interests'] = interests;
    }
    if (_isSet(budget)) {
      data['budget'] = budget;
    }
    if (_isSet(distance)) {
      data['distance'] = distance;
    }
    if (_isSet(season)) {
      data['season'] = season;
    }
    return data;
  }

  static bool _isSet(String? value) => value != null && value.trim().isNotEmpty;

  static String _text(Object? value) => value is String ? value : '';

  static String? _optionalText(Object? value) {
    if (value is! String || value.trim().isEmpty) return null;
    return value;
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return value
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
  }
}
