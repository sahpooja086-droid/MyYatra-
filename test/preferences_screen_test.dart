import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:myyatra/models/travel_habits_model.dart';
import 'package:myyatra/screens/settings/preferences_screen.dart';
import 'package:myyatra/services/travel_habits_service.dart';

class _FakeTravelHabitsService implements TravelHabitsService {
  _FakeTravelHabitsService({this.initial, this.loadError, this.completer});

  final TravelHabitsModel? initial;
  final Object? loadError;
  final Completer<TravelHabitsModel?>? completer;

  int loadCalls = 0;

  @override
  Future<TravelHabitsModel?> load() async {
    loadCalls++;
    if (completer != null) return completer!.future;
    if (loadError != null) throw loadError!;
    return initial;
  }

  @override
  Future<void> save(TravelHabitsModel habits) async {}
}

Future<void> _pump(WidgetTester tester, TravelHabitsService service) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: PreferencesScreen(service: service)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows a loading indicator while preferences load', (
    tester,
  ) async {
    final completer = Completer<TravelHabitsModel?>();
    await tester.pumpWidget(
      MaterialApp(
        home: PreferencesScreen(
          service: _FakeTravelHabitsService(completer: completer),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(null);
    await tester.pumpAndSettle();
  });

  testWidgets('displays every saved preference section', (tester) async {
    final service = _FakeTravelHabitsService(
      initial: const TravelHabitsModel(
        travelFrequency: 'Frequently',
        travelStyle: 'Adventure',
        usualCompanions: 'Friends',
        interests: ['Nature', 'Culture'],
        budget: 'Moderate',
        distance: 'Long distance',
        season: 'Autumn',
      ),
    );
    await _pump(tester, service);

    expect(service.loadCalls, 1);
    expect(find.text('Interests'), findsOneWidget);
    expect(find.text('Travel Habits'), findsOneWidget);
    expect(find.text('Budget'), findsOneWidget);
    expect(find.text('Distance'), findsOneWidget);
    expect(find.text('Season'), findsOneWidget);

    expect(find.text('Nature'), findsOneWidget);
    expect(find.text('Culture'), findsOneWidget);
    expect(find.text('Frequently'), findsOneWidget);
    expect(find.text('Adventure'), findsOneWidget);
    expect(find.text('Friends'), findsOneWidget);
    expect(find.text('Moderate'), findsOneWidget);
    expect(find.text('Long distance'), findsOneWidget);
    expect(find.text('Autumn'), findsOneWidget);
  });

  testWidgets('shows the no-preferences message when nothing is saved', (
    tester,
  ) async {
    await _pump(tester, _FakeTravelHabitsService());

    expect(find.text(noPreferencesMessage), findsOneWidget);
  });

  testWidgets('treats an empty saved record as no preferences', (tester) async {
    await _pump(
      tester,
      _FakeTravelHabitsService(
        initial: const TravelHabitsModel(
          travelFrequency: '',
          travelStyle: '',
          usualCompanions: '',
        ),
      ),
    );

    expect(find.text(noPreferencesMessage), findsOneWidget);
  });

  testWidgets('shows Not set for missing optional fields', (tester) async {
    await _pump(
      tester,
      _FakeTravelHabitsService(
        initial: const TravelHabitsModel(
          travelFrequency: 'Rarely',
          travelStyle: 'Nature',
          usualCompanions: 'Solo',
        ),
      ),
    );

    expect(find.text('Rarely'), findsOneWidget);
    expect(find.text('Nature'), findsOneWidget);
    expect(find.text('Solo'), findsOneWidget);
    expect(find.text('Not set'), findsNWidgets(4));
  });

  testWidgets('shows an error view when loading fails', (tester) async {
    await _pump(
      tester,
      _FakeTravelHabitsService(loadError: Exception('Could not load')),
    );

    expect(find.textContaining('Could not load'), findsOneWidget);
    expect(find.text('Not set'), findsNothing);
  });

  testWidgets('opens the editor and reloads the saved preferences afterward', (
    tester,
  ) async {
    final service = _FakeTravelHabitsService(
      initial: const TravelHabitsModel(
        travelFrequency: 'Rarely',
        travelStyle: 'Nature',
        usualCompanions: 'Solo',
        interests: ['Nature'],
      ),
    );
    var edits = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PreferencesScreen(service: service, onEdit: () async => edits++),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit preferences'));
    await tester.pumpAndSettle();
    expect(edits, 1);
    expect(service.loadCalls, 2);
    expect(find.text('Your Travel Preferences'), findsOneWidget);
  });
}
