import 'package:cloud_firestore/cloud_firestore.dart';

class DistrictModel {
  final String id;
  final String name;
  final String province;
  final String description;
  final List<String> experienceTypes;
  final DateTime? updatedAt;
  final DateTime? estimatedCostUpdatedAt;
  final int? estimatedCostMin;
  final int? estimatedCostMax;
  final List<String> seasonTags;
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

  /// Structured season values used by recommendations. Display labels are
  /// title-cased at the point of use.
  static const seasonOptions = ['spring', 'monsoon', 'summer', 'winter'];

  static const int maxEstimatedCost = 1000000;

  bool get hasKnownCost => estimatedCostMin != null && estimatedCostMax != null;

  bool get hasKnownSeason => seasonTags.isNotEmpty;

  DistrictModel({
    required this.id,
    required this.name,
    required this.province,
    required this.description,
    required this.experienceTypes,
    this.updatedAt,
    this.estimatedCostUpdatedAt,
    this.estimatedCostMin,
    this.estimatedCostMax,
    this.seasonTags = const [],
    this.travelDetails = const {},
    this.lessExplored,
    this.research = const {},
    this.replaceTravelDetails = false,
  });

  factory DistrictModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    return DistrictModel.fromMap(document.id, document.data());
  }

  factory DistrictModel.fromMap(String id, Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    final rawExperienceTypes = values['experienceTypes'];
    final rawSeasonTags = values['seasonTags'];
    final rawUpdatedAt = values['updatedAt'];

    return DistrictModel(
      id: id,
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
      estimatedCostMin: values['estimatedCostMin'] is int
          ? values['estimatedCostMin'] as int
          : null,
      estimatedCostMax: values['estimatedCostMax'] is int
          ? values['estimatedCostMax'] as int
          : null,
      seasonTags: rawSeasonTags is List
          ? (rawSeasonTags
                .whereType<String>()
                .where(seasonOptions.contains)
                .toSet()
                .toList())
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
      if (estimatedCostMin != null) 'estimatedCostMin': estimatedCostMin,
      if (estimatedCostMax != null) 'estimatedCostMax': estimatedCostMax,
      if (seasonTags.isNotEmpty) 'seasonTags': seasonTags,
      for (final key in travelDetailLabels.keys)
        if (travelDetails.containsKey(key)) key: travelDetails[key],
      if (lessExplored != null) 'lessExplored': lessExplored,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
