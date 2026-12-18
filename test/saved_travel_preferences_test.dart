import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/journey_dna.dart';
import 'package:myyatra/models/recommendation_filters.dart';
import 'package:myyatra/services/journey_dna_service.dart';
import 'package:myyatra/services/saved_travel_preferences.dart';

void main() {
  test('interprets only supported saved values without invented ranges', () {
    final saved = SavedTravelPreferences.fromMap({
      'interests': [' Nature ', 'History', 'Photography', 4, 'Nature'],
      'travelStyle': 'Cultural',
      'travelFrequency': 'Frequently',
      'usualCompanions': 'Family',
      'budget': 'Moderate',
      'distance': 'Nearby',
      'season': 'Spring',
    });
    expect(saved.journeyDna.interests, {'Nature', 'Historical'});
    expect(saved.journeyDna.habitCategories, {'Culture'});
    expect(saved.recommendations.experiences, {'Nature', 'Historical'});
    expect(saved.recommendations.season, RecommendationSeason.spring);
    expect(saved.recommendations.distance, isNull);
    expect(saved.recommendations.budget.isActive, isFalse);
    expect(
      SavedTravelPreferences.fromMap(null).recommendations.isActive,
      isFalse,
    );
  });

  test('legacy supported travel styles supply an experience default', () {
    final saved = SavedTravelPreferences.fromMap({'travelStyle': 'Historical'});
    expect(saved.recommendations.experiences, {'Historical'});
  });

  test(
    'profile interests and all recommendation fields map to live inputs',
    () {
      final saved = SavedTravelPreferences.fromMap(
        {
          'travelFrequency': 'Frequently',
          'travelStyle': 'Nature',
          'budget': 'Moderate',
          'budgetMinimumNpr': 1500,
          'budgetMaximumNpr': 12000,
          'distance': 'Long distance',
          'startingDistrictId': 'kaski',
          'season': 'Autumn',
          'interests': ['Food'],
        },
        profileInterests: ['Religious / Spiritual'],
      );

      expect(saved.journeyDna.interests, {'Religious/Spiritual'});
      expect(saved.recommendations.experiences, {'Religious/Spiritual'});
      expect(saved.recommendations.budget.minimumNpr, 1500);
      expect(saved.recommendations.budget.maximumNpr, 12000);
      expect(saved.recommendations.distance, RecommendationDistance.far);
      expect(saved.recommendations.originDistrictId, 'kaski');
      expect(saved.recommendations.season, RecommendationSeason.autumn);
    },
  );

  test(
    'Journey DNA and recommendation preferences refresh after an edit',
    () async {
      final saved = StreamController<SavedTravelPreferences>();
      final dna = JourneyDnaService(
        watchPreferences: () => saved.stream.map((value) => value.journeyDna),
      );
      addTearDown(saved.close);
      addTearDown(dna.dispose);
      dna.start();

      saved.add(
        SavedTravelPreferences.fromMap(null, profileInterests: ['Nature']),
      );
      await Future<void>.delayed(Duration.zero);
      expect(dna.travelerType, 'Nature Explorer');

      final updated = SavedTravelPreferences.fromMap(
        {
          'budgetMinimumNpr': 500,
          'budgetMaximumNpr': 9000,
          'distance': 'Nearby',
          'startingDistrictId': 'kaski',
          'season': 'Spring',
        },
        profileInterests: ['Culture'],
      );
      saved.add(updated);
      await Future<void>.delayed(Duration.zero);

      expect(dna.travelerType, 'Cultural Explorer');
      expect(updated.recommendations.experiences, {'Culture'});
      expect(updated.recommendations.budget.minimumNpr, 500);
      expect(updated.recommendations.distance, RecommendationDistance.near);
      expect(updated.recommendations.season, RecommendationSeason.spring);
    },
  );

  test('Journey DNA waits for and refreshes from saved preferences', () async {
    final preferences = StreamController<JourneyDnaPreferences>();
    final service = JourneyDnaService(
      watchPreferences: () => preferences.stream,
    );
    addTearDown(preferences.close);
    addTearDown(service.dispose);
    service.start();
    expect(service.result, isNull);
    preferences.add(const JourneyDnaPreferences(interests: {'Nature', 'Food'}));
    await Future<void>.delayed(Duration.zero);
    expect(service.travelerType, 'Mixed Traveler');
    expect(service.result?.basis, JourneyDnaBasis.preferencesOnly);
    expect(service.result?.scores.length, 6);
    preferences.add(const JourneyDnaPreferences(habitCategories: {'Culture'}));
    await Future<void>.delayed(Duration.zero);
    expect(service.travelerType, 'Cultural Explorer');
    preferences.addError(StateError('offline'));
    await Future<void>.delayed(Duration.zero);
    expect(service.hasError, isTrue);
    expect(service.result, isNull);
    preferences.add(const JourneyDnaPreferences());
    await Future<void>.delayed(Duration.zero);
    expect(service.hasError, isFalse);
    expect(service.result?.basis, JourneyDnaBasis.insufficientData);
  });
}
