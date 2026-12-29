import 'package:cloud_firestore/cloud_firestore.dart';

class DistrictFestival {
  const DistrictFestival({
    required this.name,
    required this.usualMonth,
    this.description,
  });

  final String name;
  final String usualMonth;
  final String? description;

  factory DistrictFestival.fromMap(Map<String, dynamic> data) =>
      DistrictFestival(
        name: data['name'] is String ? (data['name'] as String).trim() : '',
        usualMonth: data['usualMonth'] is String
            ? (data['usualMonth'] as String).trim()
            : '',
        description:
            data['description'] is String &&
                (data['description'] as String).trim().isNotEmpty
            ? (data['description'] as String).trim()
            : null,
      );

  Map<String, dynamic> toMap() => {
    'name': name.trim(),
    'usualMonth': usualMonth.trim(),
    if (description?.trim().isNotEmpty == true)
      'description': description!.trim(),
  };
}

class DistrictLocalFood {
  const DistrictLocalFood({required this.name, this.description});

  final String name;
  final String? description;

  factory DistrictLocalFood.fromMap(Map<String, dynamic> data) =>
      DistrictLocalFood(
        name: data['name'] is String ? (data['name'] as String).trim() : '',
        description:
            data['description'] is String &&
                (data['description'] as String).trim().isNotEmpty
            ? (data['description'] as String).trim()
            : null,
      );

  Map<String, dynamic> toMap() => {
    'name': name.trim(),
    if (description?.trim().isNotEmpty == true)
      'description': description!.trim(),
  };
}

/// Short public alias for the existing district festival model.
typedef Festival = DistrictFestival;

/// Short public alias for the existing district local food model.
typedef LocalDish = DistrictLocalFood;

/// Both cultural collections fetched for one existing district.
class DistrictCulturalInfo {
  const DistrictCulturalInfo({
    required this.districtId,
    this.festivals = const [],
    this.localDishes = const [],
  });

  final String districtId;
  final List<Festival> festivals;
  final List<LocalDish> localDishes;

  factory DistrictCulturalInfo.fromDistrict(DistrictModel district) =>
      DistrictCulturalInfo(
        districtId: district.id,
        festivals: List.unmodifiable(district.festivals),
        localDishes: List.unmodifiable(district.localFoods),
      );

  bool get isEmpty => festivals.isEmpty && localDishes.isEmpty;
}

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
  final List<DistrictFestival> festivals;
  final List<DistrictLocalFood> localFoods;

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
    this.festivals = const [],
    this.localFoods = const [],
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

  factory DistrictModel.fromFirestoreWithCulture(
    DocumentSnapshot<Map<String, dynamic>> document, {
    required List<DistrictFestival> festivals,
    required List<DistrictLocalFood> localFoods,
  }) {
    final data = document.data();
    if (data == null) return DistrictModel.fromFirestore(document);
    final cultureData = Map<String, dynamic>.from(data);
    if (cultureData['cultureStorageVersion'] == 2 || festivals.isNotEmpty) {
      cultureData['culturalFestivals'] = festivals
          .map((item) => item.toMap())
          .toList(growable: false);
    }
    if (cultureData['cultureStorageVersion'] == 2 || localFoods.isNotEmpty) {
      cultureData['localFoods'] = localFoods
          .map((item) => item.toMap())
          .toList(growable: false);
    }
    return DistrictModel.fromMap(
      document.id,
      cultureData,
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
    List<T> parseEntries<T>(
      dynamic raw,
      T Function(Map<String, dynamic>) parse,
    ) {
      if (raw is! List) return const [];
      final entries = raw
          .whereType<Map>()
          .map((value) => parse(Map<String, dynamic>.from(value)))
          .where(
            (value) => value is DistrictFestival
                ? (value as DistrictFestival).name.isNotEmpty &&
                      (value as DistrictFestival).usualMonth.isNotEmpty
                : (value as DistrictLocalFood).name.isNotEmpty,
          )
          .toList();
      return entries;
    }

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
      festivals: _uniqueFestivals(
        parseEntries(values['culturalFestivals'], DistrictFestival.fromMap),
      ),
      localFoods: _uniqueFoods(
        parseEntries(values['localFoods'], DistrictLocalFood.fromMap),
      ),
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

  Map<String, dynamic> toFirestore({bool forCreate = false}) {
    return {
      'name': name,
      'province': province,
      'description': description,
      'experienceTypes': experienceTypes,
      if (forCreate ||
          festivals.isNotEmpty ||
          localFoods.isNotEmpty ||
          replaceTravelDetails)
        'cultureStorageVersion': 2,
      for (final key in travelDetailLabels.keys)
        if (travelDetails.containsKey(key)) key: travelDetails[key],
      if (lessExplored != null) 'lessExplored': lessExplored,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  static List<DistrictFestival> _uniqueFestivals(
    List<DistrictFestival> values,
  ) {
    final seen = <String>{};
    return values
        .where(
          (value) => seen.add(
            '${value.name.trim().toLowerCase()}|${value.usualMonth.trim().toLowerCase()}',
          ),
        )
        .toList();
  }

  static List<DistrictLocalFood> _uniqueFoods(List<DistrictLocalFood> values) {
    final seen = <String>{};
    return values
        .where((value) => seen.add(value.name.trim().toLowerCase()))
        .toList();
  }
}
