import 'package:cloud_firestore/cloud_firestore.dart';

/// A tourist place associated with a district.
class PlaceModel {
  const PlaceModel({
    required this.id,
    required this.name,
    required this.category,
    required this.districtId,
    required this.description,
    this.imageUrl,
    this.updatedAt,
    this.catalogRef,
  });

  final String id;
  final DocumentReference<Map<String, dynamic>>? catalogRef;
  final String name;
  final String category;
  final String districtId;
  final String description;
  final String? imageUrl;
  final DateTime? updatedAt;

  /// Copy into a visit at creation time. The stored name survives changes to
  /// the catalog and is the display name for that historical visit.
  Map<String, String> toVisitSnapshot() => Map.unmodifiable({
    'placeId': id,
    'placeName': name,
    'districtId': districtId,
  });

  factory PlaceModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    return PlaceModel.fromMap(
      document.id,
      document.data(),
      catalogRef: document.reference,
    );
  }

  factory PlaceModel.fromMap(
    String id,
    Map<String, dynamic>? data, {
    DocumentReference<Map<String, dynamic>>? catalogRef,
  }) {
    final values = data ?? const <String, dynamic>{};
    final rawUpdatedAt = values['updatedAt'];
    return PlaceModel(
      id: id,
      catalogRef: catalogRef,
      name: values['name'] is String ? values['name'] as String : '',
      category: values['category'] is String
          ? values['category'] as String
          : '',
      districtId: values['districtId'] is String
          ? values['districtId'] as String
          : '',
      description: values['description'] is String
          ? values['description'] as String
          : '',
      imageUrl: values['imageUrl'] is String
          ? values['imageUrl'] as String
          : null,
      updatedAt: switch (rawUpdatedAt) {
        Timestamp timestamp => timestamp.toDate(),
        DateTime dateTime => dateTime,
        _ => null,
      },
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'name': name,
      'category': category,
      'districtId': districtId,
      'description': description,
      if (imageUrl != null) 'imageUrl': imageUrl,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }
}
