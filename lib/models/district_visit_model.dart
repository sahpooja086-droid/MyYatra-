import 'package:cloud_firestore/cloud_firestore.dart';

/// A saved visit to a Nepal district for the signed-in user.
class DistrictVisitModel {
  const DistrictVisitModel({
    required this.districtId,
    required this.name,
    required this.visitedAt,
  });

  final String districtId;
  final String name;
  final DateTime visitedAt;

  factory DistrictVisitModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    return DistrictVisitModel.fromMap(document.id, document.data());
  }

  factory DistrictVisitModel.fromMap(String id, Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    return DistrictVisitModel(
      districtId: values['districtId'] is String
          ? values['districtId'] as String
          : id,
      name: values['name'] is String ? values['name'] as String : '',
      visitedAt: switch (values['visitedAt']) {
        Timestamp timestamp => timestamp.toDate(),
        DateTime dateTime => dateTime,
        _ => DateTime.now(),
      },
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'districtId': districtId,
      'name': name,
      'visitedAt': Timestamp.fromDate(visitedAt),
    };
  }
}
