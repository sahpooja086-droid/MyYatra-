import 'package:cloud_firestore/cloud_firestore.dart';

/// One visitor group per catalog child. An absent fee never means free.
class EntryRequirement {
  EntryRequirement._(
    this.kind,
    this.name,
    this.visitor,
    this.status,
    this.price,
    this.source,
    this.verified,
    this.notes,
  );
  final String kind, name, visitor, status, price, source;
  final DateTime verified;
  final List<String> notes;
  bool get outdated =>
      DateTime.now().difference(verified) > const Duration(days: 180);

  static EntryRequirement? parse(Map<String, dynamic> data) {
    final kind = data['kind'],
        visitor = data['visitor'],
        status = data['status'],
        source = data['source'],
        date = data['verified'],
        name = data['name'],
        fee = data['fee'];
    if (!['Ticket', 'Permit'].contains(kind) ||
        !['Required', 'Not Required'].contains(status) ||
        ![
          'All',
          'Nepali',
          'Indian',
          'SAARC',
          'Chinese',
          'Foreign',
          'Student',
          'Child',
          'Foreign (non-SAARC)',
        ].contains(visitor) ||
        name is! String ||
        name.trim().isEmpty ||
        name.length > 120 ||
        source is! String ||
        source.length > 500 ||
        !RegExp(r'^https://([a-z0-9-]+\.)*(gov\.np|ntnc\.org\.np)/[^\s]*$')
            .hasMatch(source) ||
        date is! Timestamp ||
        date.toDate().isAfter(DateTime.now()) ||
        date.toDate().isBefore(DateTime.utc(1900)) ||
        data.containsKey('fee') != data.containsKey('currency') ||
        (data.containsKey('fee') &&
            (status != 'Required' ||
                fee is! num ||
                !fee.isFinite ||
                fee < 0 ||
                fee > 999999999 ||
                !['NPR', 'USD', 'INR'].contains(data['currency'])))) {
      return null;
    }
    final notes = <String>[];
    for (final key in ['documents', 'validity', 'instructions']) {
      final value = data[key];
      if (value == null) continue;
      if (value is! String || value.trim().isEmpty || value.length > 500) {
        return null;
      }
      notes.add('${key[0].toUpperCase()}${key.substring(1)}: $value');
    }
    return EntryRequirement._(
      kind,
      name,
      visitor,
      status,
      status == 'Not Required'
          ? ''
          : fee == null
          ? 'Fee unavailable'
          : '${data['currency']} $fee',
      source,
      date.toDate().toUtc(),
      notes,
    );
  }
}
