import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/nepal_district_directory.dart';
import 'place_model.dart';

/// A private record of a place or district the signed-in user has visited.
///
/// Uses the personal travel visit contract, including district-only setup
/// visits made from onboarding or a district page.
class VisitModel {
  const VisitModel({
    required this.id,
    required this.districtId,
    this.districtName,
    this.placeId = '',
    this.placeName = '',
    this.visitedAt,
    this.notes = '',
    this.rating,
    this.createdAt,
    this.updatedAt,
  });

  factory VisitModel.fromOnboarding(NepalDistrict district) => VisitModel(
    id: 'onboarding--${district.id}',
    districtId: district.id,
    districtName: district.name,
  );

  factory VisitModel.fromDistrictPage(NepalDistrict district) =>
      VisitModel.districtOnly(district);

  factory VisitModel.forPlace({
    required String id,
    required PlaceModel place,
    required DateTime visitedAt,
    required int rating,
  }) {
    final snapshot = place.toVisitSnapshot();
    return VisitModel(
      id: id,
      districtId: snapshot['districtId']!,
      placeId: snapshot['placeId']!,
      placeName: snapshot['placeName']!,
      visitedAt: visitedAt,
      rating: rating,
    );
  }

  /// The shared record for undated visits made from onboarding or a district
  /// page.
  factory VisitModel.districtOnly(NepalDistrict district) => VisitModel(
    id: 'district--${district.id}',
    districtId: district.id,
    districtName: district.name,
  );

  final String id;
  final String districtId;
  final String? districtName;
  final String placeId;
  final String placeName;
  final DateTime? visitedAt;
  final String notes;
  final int? rating;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isOnboardingVisit => id == 'onboarding--$districtId';
  bool get isDistrictOnlyVisit =>
      isOnboardingVisit || id == 'district--$districtId';

  factory VisitModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) => VisitModel.fromMap(document.id, document.data());

  factory VisitModel.fromMap(String id, Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    return VisitModel(
      id: id,
      districtId: values['districtId'] as String? ?? '',
      districtName: values['districtName'] as String?,
      placeId: values['placeId'] as String? ?? '',
      placeName: values['placeName'] as String? ?? '',
      visitedAt: _asDate(values['visitedAt']),
      notes: values['notes'] as String? ?? '',
      rating: values['rating'] as int?,
      createdAt: _asDate(values['createdAt']),
      updatedAt: _asDate(values['updatedAt']),
    );
  }

  Map<String, dynamic> toFirestore() => {
    'districtId': districtId,
    'visitedAt': _timestamp(visitedAt),
    'createdAt': _timestamp(createdAt) ?? FieldValue.serverTimestamp(),
    'updatedAt': FieldValue.serverTimestamp(),
    if (isDistrictOnlyVisit)
      'districtName': districtName
    else ...{
      'placeId': placeId,
      'placeName': placeName,
      'notes': notes,
      'rating': rating,
    },
  };
}

Timestamp? _timestamp(DateTime? date) =>
    date == null ? null : Timestamp.fromDate(date);

DateTime? _asDate(Object? value) => switch (value) {
  Timestamp timestamp => timestamp.toDate(),
  DateTime dateTime => dateTime,
  _ => null,
};
