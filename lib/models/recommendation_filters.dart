import 'district_model.dart';

enum RecommendationDistance { near, medium, far }

enum RecommendationSeason { spring, summer, autumn, winter }

typedef WatchRankedRecommendations =
    Stream<List<RankedRecommendation>> Function();
typedef LoadRecommendationPreferences =
    Future<RecommendationFilters?> Function();

/// An inclusive NPR range. Either bound can be left open by the traveler.
class RecommendationBudget {
  const RecommendationBudget({this.minimumNpr, this.maximumNpr});

  final int? minimumNpr;
  final int? maximumNpr;

  bool get isActive => minimumNpr != null || maximumNpr != null;

  bool get isValid =>
      (minimumNpr ?? 0) >= 0 &&
      (maximumNpr ?? 0) >= 0 &&
      (minimumNpr == null || maximumNpr == null || minimumNpr! <= maximumNpr!);

  bool overlaps(RecommendationBudget? estimate) {
    if (!isActive) return true;
    if (!isValid ||
        estimate == null ||
        !estimate.isValid ||
        estimate.minimumNpr == null ||
        estimate.maximumNpr == null) {
      return false;
    }
    return (minimumNpr == null || estimate.maximumNpr! >= minimumNpr!) &&
        (maximumNpr == null || estimate.minimumNpr! <= maximumNpr!);
  }
}

/// Metadata comes from the producer. Unknown values remain absent.
class RankedRecommendation {
  const RankedRecommendation({
    required this.district,
    this.imageUrl,
    this.estimatedBudget,
    this.distanceByOrigin = const {},
    this.seasons = const {},
    this.reasons = const [],
  });

  final DistrictModel district;
  final String? imageUrl;
  final RecommendationBudget? estimatedBudget;
  final Map<String, RecommendationDistance> distanceByOrigin;
  final Set<RecommendationSeason> seasons;
  final List<String> reasons;
}

class RecommendationFilters {
  const RecommendationFilters({
    this.budget = const RecommendationBudget(),
    this.distance,
    this.originDistrictId,
    this.season,
    this.experience,
    this.preferredExperiences = const {},
    this.lessExploredOnly = false,
  });

  final RecommendationBudget budget;
  final RecommendationDistance? distance;
  final String? originDistrictId;
  final RecommendationSeason? season;
  final String? experience;
  final Set<String> preferredExperiences;
  final bool lessExploredOnly;

  Set<String> get experiences =>
      experience == null ? preferredExperiences : {experience!};

  bool get isActive =>
      budget.isActive ||
      distance != null ||
      season != null ||
      experiences.isNotEmpty ||
      lessExploredOnly;

  RecommendationFilters withLessExploredOnly(bool value) =>
      RecommendationFilters(
        budget: budget,
        distance: distance,
        originDistrictId: originDistrictId,
        season: season,
        experience: experience,
        preferredExperiences: preferredExperiences,
        lessExploredOnly: value,
      );

  RecommendationFilters withExperience(String? value) => RecommendationFilters(
    budget: budget,
    distance: distance,
    originDistrictId: originDistrictId,
    season: season,
    experience: value,
    lessExploredOnly: lessExploredOnly,
  );

  bool matches(RankedRecommendation item) =>
      budget.overlaps(item.estimatedBudget) &&
      (distance == null ||
          (originDistrictId != null &&
              item.distanceByOrigin[originDistrictId] == distance)) &&
      (season == null || item.seasons.contains(season)) &&
      (experiences.isEmpty ||
          item.district.experienceTypes.any(experiences.contains)) &&
      (!lessExploredOnly || item.district.lessExplored == true);
}
