import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_boundaries.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/planning_preferences.dart';
import 'package:myyatra/services/recommendation_engine.dart';

void main() {
  final centers = <String, DistrictCenter>{
    'kaski': const DistrictCenter(latitude: 0, longitude: 0),
    'kathmandu': const DistrictCenter(latitude: 0, longitude: 0.5),
    'chitwan': const DistrictCenter(latitude: 0, longitude: 1.5),
    'morang': const DistrictCenter(latitude: 0, longitude: 3),
  };

  DistrictModel district(
    String id, {
    int? costMin,
    int? costMax,
    List<String> seasons = const [],
    bool? lessExplored,
  }) {
    final canonical = NepalDistrictDirectory.byId(id)!;
    return DistrictModel(
      id: canonical.id,
      name: canonical.name,
      province: canonical.province,
      description: 'Description',
      experienceTypes: const ['Culture'],
      estimatedCostMin: costMin,
      estimatedCostMax: costMax,
      seasonTags: seasons,
      lessExplored: lessExplored,
    );
  }

  PlanningPreferences preferences({
    int budgetMin = 0,
    int budgetMax = 5000,
    TravelDistancePreference distance = TravelDistancePreference.far,
    TravelSeasonPreference season = TravelSeasonPreference.any,
  }) {
    return PlanningPreferences(
      budgetMin: budgetMin,
      budgetMax: budgetMax,
      distance: distance,
      season: season,
      startingDistrictId: 'kaski',
      startingDistrictName: 'Kaski',
    );
  }

  RecommendationResult run({
    required PlanningPreferences prefs,
    required List<DistrictModel> districts,
    Set<String> visited = const {},
  }) {
    return RecommendationEngine.recommend(
      preferences: prefs,
      districts: districts,
      visitedDistrictIds: visited,
      centerOf: (id) => centers[id],
    );
  }

  List<String> ids(RecommendationResult result) =>
      result.items.map((item) => item.district.id).toList();

  test('applies the max-reach distance filter', () {
    final catalog = [
      district('kathmandu'),
      district('chitwan'),
      district('morang'),
    ];
    expect(
      ids(
        run(
          prefs: preferences(distance: TravelDistancePreference.near),
          districts: catalog,
        ),
      ),
      ['kathmandu'],
    );
    expect(
      ids(
        run(
          prefs: preferences(distance: TravelDistancePreference.medium),
          districts: catalog,
        ),
      ),
      ['kathmandu', 'chitwan'],
    );
    expect(
      ids(
        run(
          prefs: preferences(distance: TravelDistancePreference.far),
          districts: catalog,
        ),
      ),
      ['kathmandu', 'chitwan', 'morang'],
    );
  });

  test('filters known costs to the budget overlap', () {
    final result = run(
      prefs: preferences(budgetMin: 1000, budgetMax: 5000),
      districts: [
        district('kathmandu', costMin: 1000, costMax: 3000),
        district('chitwan', costMin: 8000, costMax: 10000),
        district('morang'),
      ],
    );
    expect(ids(result), ['kathmandu', 'morang']);
    expect(
      result.items
          .firstWhere((item) => item.district.id == 'morang')
          .unknownBadges,
      contains('Cost unknown'),
    );
  });

  test('filters a selected season but keeps unknown seasons with a badge', () {
    final result = run(
      prefs: preferences(season: TravelSeasonPreference.winter),
      districts: [
        district('kathmandu', seasons: const ['winter']),
        district('chitwan', seasons: const ['summer']),
        district('morang'),
      ],
    );
    expect(ids(result), ['kathmandu', 'morang']);
    expect(
      result.items
          .firstWhere((item) => item.district.id == 'morang')
          .unknownBadges,
      contains('Season unknown'),
    );
  });

  test('any season does not filter on season tags', () {
    final result = run(
      prefs: preferences(season: TravelSeasonPreference.any),
      districts: [
        district(
          'kathmandu',
          costMin: 1000,
          costMax: 3000,
          seasons: const ['winter'],
        ),
        district(
          'chitwan',
          costMin: 1000,
          costMax: 3000,
          seasons: const ['summer'],
        ),
      ],
    );
    expect(ids(result), ['kathmandu', 'chitwan']);
    expect(result.items.every((item) => item.unknownBadges.isEmpty), isTrue);
  });

  test('excludes visited districts and ranks known matches first', () {
    final result = run(
      prefs: preferences(budgetMin: 1000, budgetMax: 5000),
      visited: {'kathmandu'},
      districts: [
        district('kathmandu', costMin: 1000, costMax: 2000),
        district('morang'),
        district('chitwan', costMin: 2000, costMax: 4000),
      ],
    );
    expect(ids(result), ['chitwan', 'morang']);
  });

  test('requires a canonical starting district', () {
    final prefs = PlanningPreferences(
      budgetMin: 0,
      budgetMax: 5000,
      distance: TravelDistancePreference.far,
      season: TravelSeasonPreference.any,
      startingDistrictId: 'atlantis',
      startingDistrictName: 'Atlantis',
    );
    expect(
      () => run(prefs: prefs, districts: const []),
      throwsA(isA<PlanningPreferencesException>()),
    );
  });
}
