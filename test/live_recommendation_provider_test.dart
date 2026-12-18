import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/journey_dna.dart';
import 'package:myyatra/models/journey_models.dart';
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

  test(
    'ranks interest matches first and explains factual preference matches',
    () {
      final results = provider.rank(
        districts: [
          district('culture', ['Culture']),
          district('nature', ['Nature']),
        ],
        visitedDistrictIds: const {},
        preferences: const RecommendationFilters(
          preferredExperiences: {'Nature'},
        ),
      );
      expect(results.map((value) => value.district.id), ['nature', 'culture']);
      expect(results.first.reasons, ['Matches your interest in Nature.']);
    },
  );

  test('excludes visited districts and uses deterministic ties', () {
    final results = provider.rank(
      districts: [
        district('z', ['Culture']),
        district('a', ['Culture']),
        district('seen', ['Nature']),
      ],
      visitedDistrictIds: const {'seen'},
      preferences: const RecommendationFilters(),
    );
    expect(results.map((value) => value.district.id), ['a', 'z']);
    expect(results.first.reasons, ['Explore a district you have not visited.']);
  });

  test('uses Journey DNA category scores when available', () {
    final dna = JourneyDna.score(activityCategories: const ['Adventure']);
    final results = provider.rank(
      districts: [
        district('trail', ['Adventure']),
      ],
      visitedDistrictIds: const {},
      preferences: const RecommendationFilters(),
      journeyDna: dna,
    );
    expect(results.single.reasons, ['Fits your Adventure travel style.']);
  });

  test('uses gap missing experience types to rank and explain results', () {
    const gap = GapAnalysisModel(
      visitedDistricts: 1,
      targetDistricts: 3,
      unvisitedDistricts: ['culture', 'nature'],
      missingExperienceTypes: ['Culture'],
      coveragePercent: 33,
    );
    final results = provider.rank(
      districts: [
        district('nature', ['Nature']),
        district('culture', ['Culture']),
      ],
      visitedDistrictIds: const {},
      preferences: const RecommendationFilters(),
      gapAnalysis: gap,
    );
    expect(results.map((value) => value.district.id), ['culture', 'nature']);
    expect(results.first.reasons, [
      'Adds the Culture experiences missing from your journey.',
    ]);
  });

  test('less-explored tag keeps DNA and gap reasons', () {
    final results = provider.rank(
      districts: [
        DistrictModel(
          id: 'culture',
          name: 'Culture',
          province: 'Bagmati',
          description: '',
          experienceTypes: const ['Culture'],
          lessExplored: true,
        ),
      ],
      visitedDistrictIds: const {},
      preferences: const RecommendationFilters(),
      journeyDna: JourneyDna.score(activityCategories: const ['Culture']),
      gapAnalysis: const GapAnalysisModel(
        visitedDistricts: 0,
        targetDistricts: 2,
        unvisitedDistricts: ['culture', 'nature'],
        missingExperienceTypes: ['Culture'],
        coveragePercent: 0,
      ),
    );
    expect(results.single.reasons, ['Fits your Culture travel style.']);
  });

  test('empty catalog returns no recommendations', () {
    expect(
      provider.rank(
        districts: const [],
        visitedDistrictIds: const {},
        preferences: const RecommendationFilters(),
      ),
      isEmpty,
    );
  });

  test('connects catalog cost ranges and best-season labels to filters', () {
    final result = provider
        .rank(
          districts: [
            DistrictModel(
              id: 'verified',
              name: 'Verified',
              province: 'Bagmati',
              description: '',
              experienceTypes: const ['Nature'],
              travelDetails: const {
                'estimatedCost': 'NPR 1,000 to 2,500',
                'bestSeason': 'Spring and October',
              },
            ),
          ],
          visitedDistrictIds: const {},
          preferences: const RecommendationFilters(),
        )
        .single;

    expect(result.estimatedBudget?.minimumNpr, 1000);
    expect(result.estimatedBudget?.maximumNpr, 2500);
    expect(result.seasons, {
      RecommendationSeason.spring,
      RecommendationSeason.autumn,
    });
  });

  test('leaves missing and ambiguous catalog metadata unavailable', () {
    final results = provider
        .rank(
          districts: [
            DistrictModel(
              id: 'ambiguous',
              name: 'Ambiguous',
              province: 'Bagmati',
              description: '',
              experienceTypes: const ['Nature'],
              travelDetails: const {
                'estimatedCost': '1,000 per day, 2,000 total',
                'bestSeason': 'Information not available yet',
              },
            ),
          ],
          visitedDistrictIds: const {},
          preferences: const RecommendationFilters(),
        )
        .single;

    expect(results.estimatedBudget, isNull);
    expect(results.distanceByOrigin, isEmpty);
    expect(results.seasons, isEmpty);
  });
}
