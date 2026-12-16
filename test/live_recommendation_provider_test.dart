import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/journey_dna.dart';
import 'package:myyatra/models/recommendation_filters.dart';
import 'package:myyatra/services/live_recommendation_provider.dart';

void main() {
  const provider = LiveRecommendationProvider();
  DistrictModel district(String id, List<String> experiences) => DistrictModel(
    id: id,
    name: id,
    province: 'Bagmati',
    description: '',
    experienceTypes: experiences,
  );

  test('ranks interest matches first and explains factual preference matches', () {
    final results = provider.rank(
      districts: [district('culture', ['Culture']), district('nature', ['Nature'])],
      visitedDistrictIds: const {},
      preferences: const RecommendationFilters(
        preferredExperiences: {'Nature'},
      ),
    );
    expect(results.map((value) => value.district.id), ['nature', 'culture']);
    expect(results.first.reasons, ['Matches your interest in Nature.']);
  });

  test('excludes visited districts and uses deterministic ties', () {
    final results = provider.rank(
      districts: [district('z', ['Culture']), district('a', ['Culture']), district('seen', ['Nature'])],
      visitedDistrictIds: const {'seen'},
      preferences: const RecommendationFilters(),
    );
    expect(results.map((value) => value.district.id), ['a', 'z']);
    expect(results.first.reasons, ['Explore a district you have not visited.']);
  });

  test('uses Journey DNA category scores when available', () {
    final dna = JourneyDna.score(
      activityCategories: const ['Adventure'],
    );
    final results = provider.rank(
      districts: [district('trail', ['Adventure'])],
      visitedDistrictIds: const {},
      preferences: const RecommendationFilters(),
      journeyDna: dna,
    );
    expect(results.single.reasons, ['Fits your Adventure travel style.']);
  });

  test('empty catalog returns no recommendations', () {
    expect(provider.rank(
      districts: const [],
      visitedDistrictIds: const {},
      preferences: const RecommendationFilters(),
    ), isEmpty);
  });
}
