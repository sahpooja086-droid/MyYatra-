import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/entry_requirement.dart';
import 'package:myyatra/widgets/entry_requirements.dart';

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
  testWidgets(
    'loading, retry, missing permit fees, exemption and outdated ticket',
    (t) async {
      final pending = Completer<List<Map<String, dynamic>>>();
      var calls = 0;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryRequirements(
              parent: null,
              load: () async {
                if (calls++ == 0) return pending.future;
                return [
                  sample,
                  {...sample, 'visitor': 'Child', 'status': 'Not Required'},
                  {
                    ...sample,
                    'kind': 'Ticket',
                    'fee': 50,
                    'currency': 'USD',
                    'verified': Timestamp.fromDate(DateTime(2000)),
                  },
                ];
              },
            ),
          ),
        ),
      );
      await t.tap(find.text('Tickets and permits'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      pending.completeError(StateError('Offline'));
      await t.pumpAndSettle();
      await t.tap(find.textContaining('Retry'));
      await t.pumpAndSettle();
      expect(find.textContaining('Fee unavailable'), findsOneWidget);
      expect(find.text('Not Required'), findsOneWidget);
      expect(find.textContaining('Outdated'), findsOneWidget);
      expect(find.textContaining('USD'), findsNothing);
    },
  );
}
