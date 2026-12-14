import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:myyatra/models/travel_habits_model.dart';
import 'package:myyatra/screens/settings/travel_habits_screen.dart';
import 'package:myyatra/services/travel_habits_service.dart';

class _FakeTravelHabitsService implements TravelHabitsService {
  _FakeTravelHabitsService({this.initial, this.loadError, this.saveError});

  final TravelHabitsModel? initial;
  final Object? loadError;
  final Object? saveError;

  int loadCalls = 0;
  TravelHabitsModel? saved;

  @override
  Future<TravelHabitsModel?> load() async {
    loadCalls++;
    if (loadError != null) throw loadError!;
    return initial;
  }

  @override
  Future<void> save(TravelHabitsModel habits) async {
    if (saveError != null) throw saveError!;
    saved = habits;
  }
}

Future<void> _pump(WidgetTester tester, TravelHabitsService service) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(home: TravelHabitsScreen(service: service)),
  );
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(ChoiceChip, label));
  await tester.pump();
}

void main() {
  testWidgets('shows the heading and all options', (tester) async {
    await _pump(tester, _FakeTravelHabitsService());

    expect(find.text('Your Travel Habits'), findsOneWidget);
    for (final label in [
      'Frequently',
      'Occasionally',
      'Rarely',
      'Adventure',
      'Cultural',
      'Relaxation',
      'Historical',
      'Nature',
      'Family',
      'Friends',
      'Others',
      'Solo',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'missing $label');
    }
  });

  testWidgets('save does nothing until one option per section is selected',
      (tester) async {
    final service = _FakeTravelHabitsService();
    await _pump(tester, service);

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(service.saved, isNull);

    await _select(tester, 'Frequently');
    await _select(tester, 'Adventure');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(service.saved, isNull);
  });

  testWidgets('saves the selected preferences with the user document',
      (tester) async {
    final service = _FakeTravelHabitsService();
    await _pump(tester, service);

    await _select(tester, 'Occasionally');
    await _select(tester, 'Nature');
    await _select(tester, 'Family');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(service.saved, isNotNull);
    expect(service.saved!.travelFrequency, 'Occasionally');
    expect(service.saved!.travelStyle, 'Nature');
    expect(service.saved!.usualCompanions, 'Family');
    expect(find.text('Travel habits saved'), findsOneWidget);
  });

  testWidgets('loads previously saved preferences', (tester) async {
    final service = _FakeTravelHabitsService(
      initial: const TravelHabitsModel(
        travelFrequency: 'Rarely',
        travelStyle: 'Historical',
        usualCompanions: 'Solo',
      ),
    );
    await _pump(tester, service);

    expect(service.loadCalls, 1);

    final frequencyChip =
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Rarely'));
    expect(frequencyChip.selected, isTrue);
    final styleChip = tester
        .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Historical'));
    expect(styleChip.selected, isTrue);
    final companionsChip =
        tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Solo'));
    expect(companionsChip.selected, isTrue);
  });

  testWidgets('shows an error view when loading fails', (tester) async {
    final service = _FakeTravelHabitsService(
      loadError: Exception('Could not load'),
    );
    await _pump(tester, service);

    expect(find.textContaining('Could not load'), findsOneWidget);
  });

  testWidgets('shows an error message when saving fails', (tester) async {
    final service = _FakeTravelHabitsService(
      saveError: Exception('Could not save'),
    );
    await _pump(tester, service);

    await _select(tester, 'Frequently');
    await _select(tester, 'Cultural');
    await _select(tester, 'Friends');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not save'), findsOneWidget);
  });
}
