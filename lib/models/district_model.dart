import 'package:cloud_firestore/cloud_firestore.dart';

class DistrictModel {
  final String id;
  final DocumentReference<Map<String, dynamic>>? catalogRef;
  final String name;
  final String province;
  final String description;
  final List<String> experienceTypes;
  final DateTime? updatedAt;
  final DateTime? estimatedCostUpdatedAt;
  final Map<String, String> travelDetails;
  final bool? lessExplored;
  final Map<String, dynamic> research;
  final bool replaceTravelDetails;

  static const unavailableInformation = 'Information not available yet';

  static const travelDetailLabels = {
    'bestSeason': 'Best season',
    'estimatedCost': 'Estimated cost range (NPR)',
    'transportNotes': 'Transport notes',
    'safetyTips': 'Safety tips',
    'festivals': 'Local festivals and usual months',
    'localFood': 'Local food',
  };

  DistrictModel({
    required this.id,
    required this.name,
    required this.province,
    required this.description,
    required this.experienceTypes,
    this.updatedAt,
    this.catalogRef,
    this.estimatedCostUpdatedAt,
    this.travelDetails = const {},
    this.lessExplored,
    this.research = const {},
    this.replaceTravelDetails = false,
  });

  factory DistrictModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    return DistrictModel.fromMap(
      document.id,
      document.data(),
      catalogRef: document.reference,
    );
  }

  factory DistrictModel.fromMap(
    String id,
    Map<String, dynamic>? data, {
    DocumentReference<Map<String, dynamic>>? catalogRef,
  }) {
    final values = data ?? const <String, dynamic>{};
    final rawExperienceTypes = values['experienceTypes'];
    final rawUpdatedAt = values['updatedAt'];

    return DistrictModel(
      id: id,
      catalogRef: catalogRef,
      name: values['name'] is String ? values['name'] as String : '',
      province: values['province'] is String
          ? values['province'] as String
          : '',
      description: values['description'] is String
          ? values['description'] as String
          : '',
      experienceTypes: rawExperienceTypes is List
          ? rawExperienceTypes.whereType<String>().toList()
          : const [],
      travelDetails: {
        for (final key in travelDetailLabels.keys)
          if (values[key] is String) key: values[key] as String,
      },
      lessExplored: values['lessExplored'] is bool
          ? values['lessExplored'] as bool
          : null,
      research: values['research'] is Map<String, dynamic>
          ? Map.unmodifiable(values['research'] as Map<String, dynamic>)
          : const {},
      updatedAt: switch (rawUpdatedAt) {
        Timestamp timestamp => timestamp.toDate(),
        DateTime dateTime => dateTime,
        _ => null,
      },
      estimatedCostUpdatedAt: switch (values['estimatedCostUpdatedAt']) {
        Timestamp timestamp => timestamp.toDate(),
        DateTime dateTime => dateTime,
        _ => null,
      },
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'province': province,
      'description': description,
      'experienceTypes': experienceTypes,
      for (final key in travelDetailLabels.keys)
        if (travelDetails.containsKey(key)) key: travelDetails[key],
      if (lessExplored != null) 'lessExplored': lessExplored,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
