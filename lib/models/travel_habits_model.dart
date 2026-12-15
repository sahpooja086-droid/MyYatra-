import 'package:cloud_firestore/cloud_firestore.dart';

/// The signed-in user's stated travel preferences.
class TravelHabitsModel {
  const TravelHabitsModel({
    required this.travelFrequency,
    required this.travelStyle,
    required this.usualCompanions,
  });

  final String travelFrequency;
  final String travelStyle;
  final String usualCompanions;

  factory TravelHabitsModel.fromMap(Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    return TravelHabitsModel(
      travelFrequency: values['travelFrequency'] is String
          ? values['travelFrequency'] as String
          : '',
      travelStyle: values['travelStyle'] is String
          ? values['travelStyle'] as String
          : '',
      usualCompanions: values['usualCompanions'] is String
          ? values['usualCompanions'] as String
          : '',
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'travelFrequency': travelFrequency,
      'travelStyle': travelStyle,
      'usualCompanions': usualCompanions,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
