import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/journey_dna.dart';
import 'package:myyatra/screens/dashboard/dashboard_screen.dart';
import 'package:myyatra/screens/dashboard/journey_dna_screen.dart';
import 'package:myyatra/theme/app_theme.dart';

void main() {
  testWidgets('waits for visit data before showing the empty state', (
    tester,
  ) async {
    final visits = StreamController<Set<String>>();
    addTearDown(visits.close);
    await tester.pumpWidget(
      MaterialApp(home: JourneyDnaScreen(watchVisited: () => visits.stream)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Journey DNA unavailable'), findsNothing);
    visits.add({});
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Journey DNA unavailable'), findsOneWidget);
  });

  test('no evidence has six zero scores and no fabricated type', () {
    final result = JourneyDna.score();
    expect(result.scores.keys, NepalDistrictDirectory.experienceCategories);
    expect(result.scores.values, everyElement(0));
    expect(result.basis, JourneyDnaBasis.insufficientData);
    expect(result.travelerType, isNull);
  });

  test('preferences only can classify a traveler or return Mixed Traveler', () {
    final cultural = JourneyDna.score(
      preferences: const JourneyDnaPreferences(interests: {'Culture'}),
    );
    expect(cultural.basis, JourneyDnaBasis.preferencesOnly);
    expect(cultural.travelerType, 'Cultural Explorer');
    final mixed = JourneyDna.score(
      preferences: const JourneyDnaPreferences(
        interests: {'Culture', 'Unknown'},
        habitCategories: {'Food'},
      ),
    );
    expect(mixed.travelerType, 'Mixed Traveler');
    expect(mixed.scores['Culture'], 3);
    expect(mixed.scores['Food'], 2);
  });

  test(
    'scores unique visited district categories plus recorded activities',
    () {
      final kaski = DistrictModel(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: '',
        experienceTypes: const ['Nature', 'Nature', 'Adventure'],
      );
      final result = JourneyDna.score(
        visitedDistrictIds: const {'kaski'},
        districts: [kaski, kaski],
        activityCategories: const ['Adventure', 'Unknown'],
      );
      expect(result.basis, JourneyDnaBasis.travelHistory);
      expect(result.scores['Nature'], 1);
      expect(result.scores['Adventure'], 3);
      expect(result.travelerType, 'Adventure Explorer');
    },
  );

  testWidgets('shows the preferences-only result when there are no visits', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          watchVisited: () => Stream.value(<String>{}),
          preferences: const JourneyDnaPreferences(interests: {'Food'}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Food Explorer'), findsOneWidget);
    expect(find.text('Based on your preferences only.'), findsOneWidget);
    final food = find.byKey(const ValueKey('journey-score-Food'));
    final card = tester.widget<Container>(food);
    final decoration = card.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.rose);
    expect((decoration.border! as Border).top.color, AppColors.maroon);
    expect(
      find.descendant(of: food, matching: find.text('3 pts')),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('journey-score-Nature'))).dx,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('journey-score-Culture')))
            .dx,
      ),
    );
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Spiritual'), findsOneWidget);
  });

  testWidgets('a failed visit stream shows a retry card and recovers', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          watchVisited: () => calls++ == 0
              ? Stream.error(StateError('Fixture failure'))
              : Stream.value(<String>{}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Journey DNA could not load'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Journey DNA unavailable'), findsOneWidget);
  });

  testWidgets('the dashboard opens Journey DNA using the visited catalog', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchVisited: () => Stream.value({'kaski'}),
          watchDistricts: () => Stream.value([
            DistrictModel(
              id: 'kaski',
              name: 'Kaski',
              province: 'Gandaki',
              description: '',
              experienceTypes: const ['Nature', 'Adventure'],
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.text('Journey DNA');
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(JourneyDnaScreen), findsOneWidget);
    expect(find.text('Mixed Traveler'), findsOneWidget);
    expect(find.text('Experience scores'), findsOneWidget);
    expect(find.text('Leading category'), findsNothing);
  });
}
