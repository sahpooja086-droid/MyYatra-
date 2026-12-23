import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/journal_entry_model.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/screens/journal/journal_screen.dart';
import 'package:myyatra/services/personal_travel_service.dart';
import 'package:myyatra/services/insights_service.dart';

class _Travel extends Fake implements PersonalTravelService {
  final controller = StreamController<List<JournalEntryModel>>();
  bool failRead = false;
  int attempts = 0;
  JournalEntryModel? edited;
  @override
  Future<List<PlaceModel>> journalPlaces(String district) async => [
    const PlaceModel(
      id: 'kaski--lake',
      name: 'Lake',
      category: 'Test',
      districtId: 'kaski',
      description: '',
    ),
  ];
  late final pending = Completer<void>();
  @override
  Stream<List<JournalEntryModel>> watchJournalEntries() =>
      failRead ? Stream.error(Exception('offline')) : controller.stream;
  @override
  Future<void> addJournalEntry(JournalEntryModel entry) async {
    if (++attempts == 1) await pending.future;
    controller.add([entry]);
  }

  @override
  Future<void> updateJournalEntry(JournalEntryModel entry) async {
    edited = entry;
    throw const PersonalTravelException('Update failed');
  }

  @override
  Future<void> deleteJournalEntry(String id) async {
    throw const PersonalTravelException('Delete failed');
  }
}

void main() {
  late _Travel service;
  setUp(() {
    service = _Travel();
    TravelProfileSync.instance.recalculateOverride = () async {};
  });
  tearDown(() {
    service.controller.close();
    TravelProfileSync.instance.recalculateOverride = null;
  });
  Future<void> start(WidgetTester t, List<JournalEntryModel> entries) async {
    await t.pumpWidget(MaterialApp(home: JournalScreen(service: service)));
    service.controller.add(entries);
    await t.pumpAndSettle();
  }

  testWidgets('retry reconnects to journal updates', (t) async {
    service.failRead = true;
    await t.pumpWidget(MaterialApp(home: JournalScreen(service: service)));
    await t.pumpAndSettle();
    service.failRead = false;
    await t.tap(find.text('Retry'));
    await t.pump();
    service.controller.add([]);
    await t.pumpAndSettle();
    expect(find.text('Your journal is empty'), findsOneWidget);
  });

  testWidgets(
    'private journal validates text, prevents duplicate saves and retries a retained draft',
    (t) async {
      t.view.physicalSize = const Size(320, 570);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await start(t, []);
      await t.tap(find.byTooltip('Add journal entry'));
      await t.pumpAndSettle();
      final fields = find.byType(TextFormField);
      final save = find.text('Save entry');
      await t.enterText(fields.first, '  ');
      await t.ensureVisible(save);
      await t.tap(save);
      await t.pumpAndSettle();
      expect(find.text('Enter a title'), findsOneWidget);
      expect(find.text('Write your entry'), findsOneWidget);
      await t.enterText(fields.first, 'Walk');
      await t.enterText(fields.at(1), 'A ridge');
      await t.ensureVisible(save);
      await t.pumpAndSettle();
      await t.tap(save);
      await t.tap(save);
      await t.pump();
      expect(service.attempts, 1);
      service.pending.completeError(StateError('Offline'));
      await t.pumpAndSettle();
      expect(find.text('A ridge'), findsOneWidget);
      expect(find.textContaining('Your draft'), findsOneWidget);
      await t.ensureVisible(save);
      await t.tap(save);
      await t.pumpAndSettle();
      expect(service.attempts, 2);
      expect(find.text('Walk'), findsOneWidget);
    },
  );
  testWidgets(
    'editing prepopulates date and place and clearing district clears the place',
    (t) async {
      final date = DateTime(2023, 3, 9);
      await start(t, [
        JournalEntryModel(
          id: 'saved',
          title: 'Walk',
          body: 'Notes',
          placeId: 'kaski--lake',
          districtId: 'kaski',
          entryDate: date,
        ),
      ]);
      await t.tap(find.byTooltip('Edit journal entry'));
      await t.pumpAndSettle();
      expect(find.text('Lake'), findsOneWidget);
      await t.ensureVisible(find.text('Kaski'));
      await t.pumpAndSettle();
      await t.tap(find.text('Kaski'));
      await t.pumpAndSettle();
      final none = find.text('None');
      await t.scrollUntilVisible(
        none,
        -400,
        scrollable: find.byType(Scrollable).last,
      );
      await t.pumpAndSettle();
      await t.tap(none);
      await t.pumpAndSettle();
      expect(find.text('Place (optional)'), findsNothing);
      await t.ensureVisible(find.text('Save Changes'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save Changes'));
      await t.pumpAndSettle();
      expect(service.edited!.entryDate, date);
      expect(service.edited!.placeId, isEmpty);
      expect(service.edited!.districtId, isEmpty);
    },
  );

  testWidgets(
    'invalid edits, failed writes, unsaved confirmation and delete failures preserve original',
    (t) async {
      await start(t, [
        JournalEntryModel(
          id: 'abc',
          title: 'Original',
          body: 'Notes',
          placeId: '',
          districtId: '',
          entryDate: DateTime(2020),
        ),
      ]);
      await t.tap(find.byTooltip('Edit journal entry'));
      await t.pumpAndSettle();
      final title = find.byType(TextFormField).first;
      await t.enterText(title, '');
      await t.ensureVisible(find.text('Save Changes'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save Changes'));
      await t.pumpAndSettle();
      expect(find.text('Enter a title'), findsOneWidget);
      await t.enterText(title, 'New');
      await t.ensureVisible(find.text('Save Changes'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save Changes'));
      await t.pumpAndSettle();
      expect(find.text('Update failed'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.text('Discard'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Delete journal entry'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(find.text('Delete failed'), findsOneWidget);
      expect(find.text('Original'), findsOneWidget);
    },
  );
}
