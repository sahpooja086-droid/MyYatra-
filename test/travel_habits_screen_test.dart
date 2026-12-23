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

Future<void> _pump(
  WidgetTester tester,
  TravelHabitsService service, {
  Future<void> Function()? recalculate,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: TravelHabitsScreen(
        service: service,
        recalculatePreferences: recalculate ?? () async {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _section(String key) => find.byKey(ValueKey(key));

Finder _option(String sectionKey, String label) => find.descendant(
  of: _section(sectionKey),
  matching: find.widgetWithText(ChoiceChip, label),
);

Finder _interest(String label) => find.descendant(
  of: _section('interests-section'),
  matching: find.widgetWithText(FilterChip, label),
);

Future<void> _select(
  WidgetTester tester,
  String sectionKey,
  String label,
) async {
  await tester.tap(_option(sectionKey, label));
  await tester.pump();
}

Future<void> _toggleInterest(WidgetTester tester, String label) async {
  await tester.tap(_interest(label));
  await tester.pump();
}

Future<void> _completeHabits(WidgetTester tester) async {
  await _select(tester, 'frequency-section', 'Occasionally');
  await _select(tester, 'style-section', 'Nature');
  await _select(tester, 'companions-section', 'Family');
}

void main() {
  testWidgets('shows the heading and all options', (tester) async {
    await _pump(tester, _FakeTravelHabitsService());

    expect(find.text('Edit your travel preferences'), findsOneWidget);
    for (final label in ['Frequently', 'Occasionally', 'Rarely']) {
      expect(
        _option('frequency-section', label),
        findsOneWidget,
        reason: 'missing $label',
      );
    }
    for (final label in [
      'Adventure',
      'Cultural',
      'Relaxation',
      'Historical',
      'Nature',
    ]) {
      expect(
        _option('style-section', label),
        findsOneWidget,
        reason: 'missing $label',
      );
    }
    for (final label in ['Family', 'Friends', 'Others', 'Solo']) {
      expect(
        _option('companions-section', label),
        findsOneWidget,
        reason: 'missing $label',
      );
    }
    for (final label in travelInterestOptions) {
      expect(_interest(label), findsOneWidget, reason: 'missing $label');
    }
    for (final label in travelBudgetOptions) {
      expect(
        _option('budget-section', label),
        findsOneWidget,
        reason: 'missing $label',
      );
    }
    for (final label in travelDistanceOptions) {
      expect(
        _option('distance-section', label),
        findsOneWidget,
        reason: 'missing $label',
      );
    }
    for (final label in travelSeasonOptions) {
      expect(
        _option('season-section', label),
        findsOneWidget,
        reason: 'missing $label',
      );
    }
  });

  testWidgets(
    'save does nothing until one option per habit section is selected',
    (tester) async {
      final service = _FakeTravelHabitsService();
      await _pump(tester, service);

      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(service.saved, isNull);

      await _select(tester, 'frequency-section', 'Frequently');
      await _select(tester, 'style-section', 'Adventure');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(service.saved, isNull);
    },
  );

  testWidgets('saves the selected preferences with the user document', (
    tester,
  ) async {
    final service = _FakeTravelHabitsService();
    await _pump(tester, service);

    await _completeHabits(tester);
    await _toggleInterest(tester, 'Nature');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(service.saved, isNotNull);
    expect(service.saved!.travelFrequency, 'Occasionally');
    expect(service.saved!.travelStyle, 'Nature');
    expect(service.saved!.usualCompanions, 'Family');
    expect(service.saved!.interests, ['Nature']);
    expect(find.text('Preferences saved'), findsOneWidget);
  });

  testWidgets('saves interests, budget, distance and season', (tester) async {
    final service = _FakeTravelHabitsService();
    var recalculations = 0;
    await _pump(
      tester,
      service,
      recalculate: () async {
        recalculations++;
      },
    );

    await _completeHabits(tester);
    await _toggleInterest(tester, 'Nature');
    await _toggleInterest(tester, 'Culture');
    await _select(tester, 'budget-section', 'Moderate');
    await tester.enterText(
      find
          .descendant(
            of: _section('budget-range-section'),
            matching: find.byType(TextFormField),
          )
          .first,
      '1000',
    );
    await tester.enterText(
      find
          .descendant(
            of: _section('budget-range-section'),
            matching: find.byType(TextFormField),
          )
          .last,
      '12000',
    );
    await _select(tester, 'distance-section', 'Long distance');
    await _select(tester, 'season-section', 'Autumn');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(service.saved!.interests, containsAll(['Nature', 'Culture']));
    expect(service.saved!.budget, 'Moderate');
    expect(service.saved!.distance, 'Long distance');
    expect(service.saved!.season, 'Autumn');
    expect(service.saved!.budgetMinimumNpr, 1000);
    expect(service.saved!.budgetMaximumNpr, 12000);
    expect(recalculations, 1);
  });

  testWidgets('loads previously saved preferences', (tester) async {
    final service = _FakeTravelHabitsService(
      initial: const TravelHabitsModel(
        travelFrequency: 'Rarely',
        travelStyle: 'Historical',
        usualCompanions: 'Solo',
        interests: ['History'],
        budget: 'Luxury',
        distance: 'Nearby',
        season: 'Winter',
      ),
    );
    await _pump(tester, service);

    expect(service.loadCalls, 1);

    expect(
      tester
          .widget<ChoiceChip>(_option('frequency-section', 'Rarely'))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<ChoiceChip>(_option('style-section', 'Historical'))
          .selected,
      isTrue,
    );
    expect(
      tester.widget<ChoiceChip>(_option('companions-section', 'Solo')).selected,
      isTrue,
    );
    expect(tester.widget<FilterChip>(_interest('Historical')).selected, isTrue);
    expect(
      tester.widget<ChoiceChip>(_option('budget-section', 'Luxury')).selected,
      isTrue,
    );
    expect(
      tester.widget<ChoiceChip>(_option('distance-section', 'Nearby')).selected,
      isTrue,
    );
    expect(
      tester.widget<ChoiceChip>(_option('season-section', 'Winter')).selected,
      isTrue,
    );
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

    await _select(tester, 'frequency-section', 'Frequently');
    await _select(tester, 'style-section', 'Cultural');
    await _select(tester, 'companions-section', 'Friends');
    await _toggleInterest(tester, 'Culture');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Could not save'), findsOneWidget);
  });

  testWidgets(
    'leaving without saving discards edits and reloads saved values',
    (tester) async {
      final service = _FakeTravelHabitsService(
        initial: const TravelHabitsModel(
          travelFrequency: 'Frequently',
          travelStyle: 'Nature',
          usualCompanions: 'Family',
          interests: ['Food'],
          budget: 'Moderate',
          distance: 'Nearby',
          season: 'Spring',
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const ValueKey('open-preferences-editor'),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => TravelHabitsScreen(service: service),
                  ),
                ),
                child: const Text('Open editor'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const ValueKey('open-preferences-editor')));
      await tester.pumpAndSettle();
      await _toggleInterest(tester, 'Food');
      await _toggleInterest(tester, 'Nature');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(service.saved, isNull);

      await tester.tap(find.byKey(const ValueKey('open-preferences-editor')));
      await tester.pumpAndSettle();
      expect(service.loadCalls, 2);
      expect(tester.widget<FilterChip>(_interest('Food')).selected, isTrue);
      expect(tester.widget<FilterChip>(_interest('Nature')).selected, isFalse);
    },
  );
}
