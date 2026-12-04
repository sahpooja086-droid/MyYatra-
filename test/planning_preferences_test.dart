import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/planning_preferences.dart';

void main() {
  PlanningPreferences preferences({
    int budgetMin = 1000,
    int budgetMax = 5000,
    TravelDistancePreference distance = TravelDistancePreference.near,
    TravelSeasonPreference season = TravelSeasonPreference.any,
    String districtId = 'kaski',
    String districtName = 'Kaski',
  }) {
    return PlanningPreferences(
      budgetMin: budgetMin,
      budgetMax: budgetMax,
      distance: distance,
      season: season,
      startingDistrictId: districtId,
      startingDistrictName: districtName,
    );
  }

  test('accepts a canonical district and an ordered budget', () {
    expect(PlanningPreferences.validate(preferences()), isNull);
  });

  test(
    'rejects non-canonical districts, inverted budgets and huge budgets',
    () {
      expect(
        PlanningPreferences.validate(
          preferences(districtId: 'atlantis', districtName: 'Atlantis'),
        ),
        contains('77 districts'),
      );
      expect(
        PlanningPreferences.validate(
          preferences(budgetMin: 9000, budgetMax: 100),
        ),
        contains('maximum budget'),
      );
      expect(
        PlanningPreferences.validate(preferences(budgetMax: 2000000)),
        contains('1,000,000'),
      );
    },
  );

  test('round-trips stored values', () {
    final stored = preferences(
      distance: TravelDistancePreference.medium,
      season: TravelSeasonPreference.monsoon,
      budgetMin: 2500,
      budgetMax: 7500,
    ).toFirestore();
    final parsed = PlanningPreferences.fromMap(stored);
    expect(parsed.budgetMin, 2500);
    expect(parsed.budgetMax, 7500);
    expect(parsed.distance, TravelDistancePreference.medium);
    expect(parsed.season, TravelSeasonPreference.monsoon);
    expect(parsed.startingDistrictId, 'kaski');
    expect(parsed.startingDistrictName, 'Kaski');
  });

  test('writes the full replacement payload', () {
    final stored = preferences().toFirestore();
    expect(
      stored.keys,
      unorderedEquals([
        'budgetMin',
        'budgetMax',
        'distance',
        'season',
        'startingDistrictId',
        'startingDistrictName',
        'updatedAt',
      ]),
    );
    expect(stored['distance'], 'near');
    expect(stored['season'], 'any');
  });

  test('formats budget labels with thousands separators', () {
    expect(
      preferences(budgetMin: 0, budgetMax: 125000).budgetLabel,
      'NPR 0 – 125,000',
    );
  });
}
