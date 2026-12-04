import '../data/nepal_district_boundaries.dart';
import '../data/nepal_district_directory.dart';
import '../models/district_model.dart';
import '../models/planning_preferences.dart';
import 'district_distance.dart';

class RecommendedDistrict {
  const RecommendedDistrict({
    required this.district,
    required this.catalog,
    required this.distanceKm,
    required this.budgetKnown,
    required this.budgetMatches,
    required this.seasonKnown,
    required this.seasonMatches,
    required this.unknownBadges,
    required this.reasons,
  });

  final NepalDistrict district;
  final DistrictModel? catalog;
  final double distanceKm;
  final bool budgetKnown;
  final bool budgetMatches;
  final bool seasonKnown;
  final bool seasonMatches;
  final List<String> unknownBadges;
  final List<String> reasons;
}

class RecommendationResult {
  const RecommendationResult({
    required this.preferences,
    required this.startingDistrict,
    required this.items,
  });

  final PlanningPreferences preferences;
  final NepalDistrict startingDistrict;
  final List<RecommendedDistrict> items;

  bool get isEmpty => items.isEmpty;
}

/// Pure ranking/filtering logic so it can be tested without Firebase.
class RecommendationEngine {
  RecommendationEngine._();

  static RecommendationResult recommend({
    required PlanningPreferences preferences,
    required Iterable<DistrictModel> districts,
    required Set<String> visitedDistrictIds,
    required DistrictCenter? Function(String districtId) centerOf,
  }) {
    final startingDistrict = NepalDistrictDirectory.byId(
      preferences.startingDistrictId,
    );
    if (startingDistrict == null) {
      throw const PlanningPreferencesException(
        'Select a starting district from Nepal’s 77 districts.',
      );
    }
    final startingCenter = centerOf(startingDistrict.id);
    if (startingCenter == null) {
      return RecommendationResult(
        preferences: preferences,
        startingDistrict: startingDistrict,
        items: const [],
      );
    }

    final items = <RecommendedDistrict>[];
    for (final catalog in districts) {
      final district = NepalDistrictDirectory.byId(catalog.id);
      if (district == null || visitedDistrictIds.contains(district.id)) {
        continue;
      }
      final center = centerOf(district.id);
      if (center == null) continue;

      final distanceKm = DistrictDistance.kilometersBetween(
        startingCenter,
        center,
      );
      final maxDistance = preferences.distance.maxKilometers;
      if (maxDistance != null && distanceKm > maxDistance) continue;

      final budgetKnown = catalog.hasKnownCost;
      final budgetMatches =
          budgetKnown &&
          catalog.estimatedCostMin! <= preferences.budgetMax &&
          catalog.estimatedCostMax! >= preferences.budgetMin;
      if (budgetKnown && !budgetMatches) continue;

      final seasonKnown = catalog.hasKnownSeason;
      final seasonFilterActive =
          preferences.season != TravelSeasonPreference.any;
      final seasonMatches =
          !seasonFilterActive ||
          (seasonKnown &&
              catalog.seasonTags.contains(preferences.season.value));
      if (seasonFilterActive && seasonKnown && !seasonMatches) continue;

      final unknownBadges = <String>[
        if (!budgetKnown) 'Cost unknown',
        if (seasonFilterActive && !seasonKnown) 'Season unknown',
      ];

      items.add(
        RecommendedDistrict(
          district: district,
          catalog: catalog,
          distanceKm: distanceKm,
          budgetKnown: budgetKnown,
          budgetMatches: budgetMatches,
          seasonKnown: seasonKnown,
          seasonMatches: seasonMatches,
          unknownBadges: List.unmodifiable(unknownBadges),
          reasons: _reasons(
            catalog: catalog,
            distanceKm: distanceKm,
            budgetKnown: budgetKnown,
            seasonFilterActive: seasonFilterActive,
            season: preferences.season,
            seasonMatches: seasonMatches,
          ),
        ),
      );
    }

    items.sort((left, right) {
      final unknown = left.unknownBadges.length.compareTo(
        right.unknownBadges.length,
      );
      if (unknown != 0) return unknown;
      final distance = left.distanceKm.compareTo(right.distanceKm);
      if (distance != 0) return distance;
      final lessExplored = _lessExploredRank(left.catalog)
          .compareTo(_lessExploredRank(right.catalog));
      if (lessExplored != 0) return lessExplored;
      return left.district.name.compareTo(right.district.name);
    });

    return RecommendationResult(
      preferences: preferences,
      startingDistrict: startingDistrict,
      items: List.unmodifiable(items),
    );
  }

  static List<String> _reasons({
    required DistrictModel catalog,
    required double distanceKm,
    required bool budgetKnown,
    required bool seasonFilterActive,
    required TravelSeasonPreference season,
    required bool seasonMatches,
  }) {
    return [
      '${distanceKm.round()} km from your starting district',
      if (budgetKnown)
        'Within NPR ${formatNpr(catalog.estimatedCostMin!)} – '
            '${formatNpr(catalog.estimatedCostMax!)}'
      else
        'Estimated cost not added yet',
      if (seasonFilterActive && seasonMatches) 'Matches ${season.label}',
      if (catalog.lessExplored == true) 'Less-explored destination',
    ];
  }

  static int _lessExploredRank(DistrictModel? catalog) =>
      catalog?.lessExplored == true ? 0 : 1;
}
