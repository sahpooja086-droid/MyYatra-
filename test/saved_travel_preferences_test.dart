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
