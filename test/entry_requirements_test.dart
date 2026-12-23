import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  testWidgets(
    'planner switches scope without stale prices or duplicate reads',
    (t) async {
      await t.binding.setSurfaceSize(const Size(320, 540));
      addTearDown(() => t.binding.setSurfaceSize(null));
      var districtReads = 0, searches = 0, placeReads = 0;
      final pending = Completer<List<Map<String, dynamic>>>();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: EntryRequirements(
              parent: null,
              districtName: 'Kaski',
              load: () async {
                districtReads++;
                return [];
              },
              loadPlaces: () async {
                if (++searches == 1) throw StateError('Offline');
                return [
                  (
                    name: 'Conservation area',
                    load: () {
                      placeReads++;
                      return pending.future;
                    },
                  ),
                  (name: 'Museum', load: () async => <Map<String, dynamic>>[]),
                ];
              },
            ),
          ),
        ),
      );
      Future<void> tap(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      await tap(find.text('Tickets and permits'));
      expect(searches, 0);
      expect(find.text('Information Unavailable'), findsNWidgets(2));
      await tap(find.text('Choose a place'));
      await tap(find.text('Could not load places. Retry'));
      final picker = find.byType(DropdownButton<int>);
      expect(placeReads, 0);
      await tap(picker);
      await t.tap(find.text('Conservation area').last);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      pending.complete([
        {
          ...sample,
          'kind': 'Ticket',
          'fee': 25,
          'currency': 'NPR',
          'validity': 'One day',
        },
        {...sample, 'visitor': 'Child', 'status': 'Not Required'},
      ]);
      await t.pumpAndSettle();
      expect(find.textContaining('NPR 25'), findsOneWidget);
      expect(find.textContaining('Validity: One day'), findsOneWidget);
      expect(find.textContaining('SAARC'), findsOneWidget);
      expect(find.textContaining('Child'), findsOneWidget);
      expect(find.text('Not Required'), findsOneWidget);
      expect(find.textContaining('Last verified'), findsNWidgets(2));
      await t.ensureVisible(find.textContaining('For unlisted'));
      await t.pumpAndSettle();
      await tap(picker);
      await tap(find.text('Museum').last);
      expect(find.textContaining('NPR'), findsNothing);
      expect(find.text('Information Unavailable'), findsNWidgets(2));
      await tap(picker);
      await tap(find.text('Conservation area').last);
      expect(find.textContaining('NPR 25'), findsOneWidget);
      await tap(picker);
      await tap(find.text('Kaski district').last);
      expect(find.textContaining('NPR'), findsNothing);
      expect([districtReads, searches, placeReads], [1, 2, 1]);
      expect(t.takeException(), isNull);
    },
  );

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
      const channel = MethodChannel('myyatra/entry-source');
      final messenger = t.binding.defaultBinaryMessenger;
      MethodCall? opened;
      messenger.setMockMethodCallHandler(channel, (call) async {
        opened = call;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final link = find.text('Open official source').first;
      await t.ensureVisible(link);
      await t.pumpAndSettle();
      await t.tap(link);
      await t.pumpAndSettle();
      expect(opened?.method, 'open');
      expect(opened?.arguments, sample['source']);
    },
  );
}
