import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/recommendation_filters.dart';
import 'package:myyatra/models/travel_habits_model.dart';
import 'package:myyatra/screens/recommendations/yatra_planner_screen.dart';
import 'package:myyatra/services/travel_habits_service.dart';

class _FakeTravelHabitsService implements TravelHabitsService {
  _FakeTravelHabitsService(this.initial);

  final TravelHabitsModel? initial;
  TravelHabitsModel? saved;
  int loadCalls = 0;

  @override
  Future<TravelHabitsModel?> load() async {
    loadCalls++;
    return saved ?? initial;
  }

  @override
  Future<void> save(TravelHabitsModel habits) async {
    saved = habits;
  }
}

DistrictModel _district(String id) => DistrictModel(
  id: id,
  name: id,
  province: 'Bagmati',
  description: '',
  experienceTypes: const ['Nature'],
);

void main() {
  testWidgets('planner loads saved preferences, filters and preserves habits', (
    tester,
  ) async {
    final service = _FakeTravelHabitsService(
      const TravelHabitsModel(
        travelFrequency: 'Occasionally',
        travelStyle: 'Nature',
        usualCompanions: 'Family',
        interests: ['Nature'],
        budget: 'Moderate',
        budgetMinimumNpr: 1000,
        budgetMaximumNpr: 5000,
        distance: 'Nearby',
        season: 'Autumn',
        startingDistrictId: 'kathmandu',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: YatraPlannerScreen(
          habitsService: service,
          watchRanked: () => Stream.value([
            RankedRecommendation(
              district: _district('kaski'),
              estimatedBudget: const RecommendationBudget(
                minimumNpr: 2000,
                maximumNpr: 4000,
              ),
              distanceByOrigin: const {
                'kathmandu': RecommendationDistance.near,
              },
              seasons: const {RecommendationSeason.autumn},
            ),
            RankedRecommendation(
              district: _district('mustang'),
              estimatedBudget: const RecommendationBudget(
                minimumNpr: 9000,
                maximumNpr: 12000,
              ),
              distanceByOrigin: const {'kathmandu': RecommendationDistance.far},
              seasons: const {RecommendationSeason.spring},
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final budgetFields = find.byType(TextFormField);
    expect(
      tester.widget<TextFormField>(budgetFields.at(0)).controller!.text,
      '1000',
    );
    expect(
      tester.widget<TextFormField>(budgetFields.at(1)).controller!.text,
      '5000',
    );

    final findYatra = find.text('Find My Yatra');
    await tester.ensureVisible(findYatra);
    await tester.tap(findYatra);
    await tester.pumpAndSettle();

    expect(find.text('kaski'), findsOneWidget);
    expect(find.text('mustang'), findsNothing);
    expect(service.saved, isNotNull);
    expect(service.saved!.travelFrequency, 'Occasionally');
    expect(service.saved!.travelStyle, 'Nature');
    expect(service.saved!.usualCompanions, 'Family');
    expect(service.saved!.interests, ['Nature']);
    expect(service.saved!.startingDistrictId, 'kathmandu');
    expect(service.saved!.budgetMinimumNpr, 1000);
    expect(service.saved!.budgetMaximumNpr, 5000);
    expect(service.saved!.distance, 'Nearby');
    expect(service.saved!.season, 'Autumn');
  });

  testWidgets('planner replaces planner fields while keeping habit fields', (
    tester,
  ) async {
    final service = _FakeTravelHabitsService(
      const TravelHabitsModel(
        travelFrequency: 'Frequently',
        travelStyle: 'Adventure',
        usualCompanions: 'Friends',
        interests: ['Nature', 'Culture'],
        budget: 'Luxury',
        distance: 'Nearby',
        season: 'Spring',
        startingDistrictId: 'kathmandu',
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: YatraPlannerScreen(
          habitsService: service,
          watchRanked: () => Stream.value([
            RankedRecommendation(
              district: _district('kaski'),
              estimatedBudget: const RecommendationBudget(
                minimumNpr: 3000,
                maximumNpr: 8000,
              ),
              distanceByOrigin: const {'kathmandu': RecommendationDistance.far},
              seasons: const {RecommendationSeason.winter},
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.ensureVisible(fields.at(0));
    await tester.enterText(fields.at(0), '3000');
    await tester.enterText(fields.at(1), '8000');

    final distance = find.byType(
      DropdownButtonFormField<RecommendationDistance>,
    );
    await tester.ensureVisible(distance);
    await tester.tap(distance);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Long distance').last);
    await tester.pumpAndSettle();

    final season = find.byType(DropdownButtonFormField<RecommendationSeason>);
    await tester.ensureVisible(season);
    await tester.tap(season);
    await tester.pumpAndSettle();
    await tester.tap(find.text('winter').last);
    await tester.pumpAndSettle();

    final findYatra = find.text('Find My Yatra');
    await tester.ensureVisible(findYatra);
    await tester.tap(findYatra);
    await tester.pumpAndSettle();

    expect(find.text('kaski'), findsOneWidget);
    expect(service.saved, isNotNull);
    expect(service.saved!.travelFrequency, 'Frequently');
    expect(service.saved!.travelStyle, 'Adventure');
    expect(service.saved!.usualCompanions, 'Friends');
    expect(service.saved!.interests, ['Nature', 'Culture']);
    expect(service.saved!.budget, 'Luxury');
    expect(service.saved!.startingDistrictId, 'kathmandu');
    expect(service.saved!.budgetMinimumNpr, 3000);
    expect(service.saved!.budgetMaximumNpr, 8000);
    expect(service.saved!.distance, 'Long distance');
    expect(service.saved!.season, 'Winter');
  });
}
