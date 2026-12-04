import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/planning_preferences.dart';
import 'package:myyatra/screens/planning/planning_form_screen.dart';

void main() {
  testWidgets('saves the selected budget, distance, season and district', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    PlanningPreferences? saved;
    await tester.pumpWidget(
      MaterialApp(
        home: PlanningFormScreen(
          onSave: (preferences) async => saved = preferences,
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('planning-budget-min')),
      '2000',
    );
    await tester.enterText(
      find.byKey(const Key('planning-budget-max')),
      '8000',
    );
    await tester.tap(find.text('Near'));
    await tester.pump();

    await tester.tap(find.byKey(const Key('planning-season')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Winter').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose from 77 districts'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('planning-district-search')),
      'kaski',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('planning-district-kaski')));
    await tester.pumpAndSettle();

    final save = find.byKey(const Key('planning-save-button'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saved, isNotNull);
    expect(saved!.budgetMin, 2000);
    expect(saved!.budgetMax, 8000);
    expect(saved!.distance, TravelDistancePreference.near);
    expect(saved!.season, TravelSeasonPreference.winter);
    expect(saved!.startingDistrictId, 'kaski');
    expect(saved!.startingDistrictName, 'Kaski');
  });

  testWidgets('preloads saved values when opened again', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const initial = PlanningPreferences(
      budgetMin: 5000,
      budgetMax: 12000,
      distance: TravelDistancePreference.medium,
      season: TravelSeasonPreference.monsoon,
      startingDistrictId: 'chitwan',
      startingDistrictName: 'Chitwan',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: PlanningFormScreen(initial: initial, onSave: (_) async {}),
      ),
    );

    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('planning-budget-min')))
          .controller!
          .text,
      '5000',
    );
    expect(
      tester
          .widget<TextFormField>(find.byKey(const Key('planning-budget-max')))
          .controller!
          .text,
      '12000',
    );
    expect(find.text('Chitwan · Bagmati'), findsOneWidget);
    expect(find.text('Monsoon'), findsOneWidget);
  });

  testWidgets('blocks saving until distance and district are chosen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(home: PlanningFormScreen(onSave: (_) async => saves++)),
    );
    await tester.enterText(find.byKey(const Key('planning-budget-min')), '0');
    await tester.enterText(
      find.byKey(const Key('planning-budget-max')),
      '5000',
    );
    final save = find.byKey(const Key('planning-save-button'));
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saves, 0);
    expect(
      find.text('Choose how far you are willing to travel.'),
      findsOneWidget,
    );
    expect(find.text('Choose your starting district.'), findsOneWidget);
  });
}
