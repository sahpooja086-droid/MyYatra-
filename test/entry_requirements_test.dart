import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/entry_requirement.dart';

void main() {
  final sample = <String, dynamic>{
    'kind': 'Permit',
    'visitor': 'SAARC',
    'status': 'Required',
    'name': 'Sample',
    'source': 'https://epermit.ntnc.org.np/',
    'verified': Timestamp.now(),
  };
  test('fees, currencies, visitors, authorities and verification dates are checked', () {
    expect(EntryRequirement.parse(sample)!.price, 'Fee unavailable');
    for (final changes in [
      {'fee': -1, 'currency': 'NPR'},
      {'currency': 'USD'},
      {'fee': 20, 'currency': 'XXX'},
      {'fee': double.nan, 'currency': 'USD'},
      {'visitor': 'Unknown'},
      {'status': 'Maybe'},
      {'source': 'https://ntb.gov.np.invalid/'},
      {'name': ' '},
      {
        'verified': Timestamp.fromDate(
          DateTime.now().add(const Duration(days: 1)),
        ),
      },
    ]) {
      expect(EntryRequirement.parse({...sample, ...changes}), isNull);
    }
  });
}
