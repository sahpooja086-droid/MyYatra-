import 'package:cloud_firestore/cloud_firestore.dart';

enum JourneyRecordStatus { planned, completed }

enum JourneyRecordType { trip, trek }

/// A user-created trip or trek. Trips and treks remain in separate private
/// Firestore subcollections while sharing their common date and destination
/// fields in the app.
class JourneyRecordModel {
  const JourneyRecordModel({
    required this.id,
    required this.type,
    required this.destination,
    required this.startDate,
    required this.endDate,
    this.description = '',
    this.status = JourneyRecordStatus.planned,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final JourneyRecordType type;
  final String destination;
  final String description;
  final DateTime startDate;
  final DateTime endDate;
  final JourneyRecordStatus status;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  int get durationDays => endDate.difference(startDate).inDays + 1;

  factory JourneyRecordModel.fromFirestore(
    DocumentSnapshot<Map<String, dynamic>> document, {
    required JourneyRecordType type,
  }) => JourneyRecordModel.fromMap(document.id, document.data(), type: type);

  factory JourneyRecordModel.fromMap(
    String id,
    Map<String, dynamic>? data, {
    required JourneyRecordType type,
  }) {
    final values = data ?? const <String, dynamic>{};
    return JourneyRecordModel(
      id: id,
      type: type,
      destination: values['destination'] is String
          ? values['destination'] as String
          : '',
      description: values['description'] is String
          ? values['description'] as String
          : '',
      startDate:
          _asDate(values['startDate']) ??
          DateTime.fromMillisecondsSinceEpoch(0),
      endDate:
          _asDate(values['endDate']) ?? DateTime.fromMillisecondsSinceEpoch(0),
      status: values['status'] == 'completed'
          ? JourneyRecordStatus.completed
          : JourneyRecordStatus.planned,
      createdAt: _asDate(values['createdAt']),
      updatedAt: _asDate(values['updatedAt']),
    );
  }

  JourneyRecordModel copyWith({JourneyRecordStatus? status}) =>
      JourneyRecordModel(
        id: id,
        type: type,
        destination: destination,
        description: description,
        startDate: startDate,
        endDate: endDate,
        status: status ?? this.status,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  Map<String, dynamic> toFirestore() => {
    'destination': destination.trim(),
    'description': description.trim(),
    'startDate': Timestamp.fromDate(startDate),
    'endDate': Timestamp.fromDate(endDate),
    'status': status.name,
    'createdAt': createdAt == null
        ? FieldValue.serverTimestamp()
        : Timestamp.fromDate(createdAt!),
    'updatedAt': FieldValue.serverTimestamp(),
  };
}

DateTime? _asDate(Object? value) => switch (value) {
  Timestamp timestamp => timestamp.toDate(),
  DateTime dateTime => dateTime,
  _ => null,
};
