import '../models/district_model.dart';
import '../models/journey_dna.dart';
import '../models/recommendation_filters.dart';

/// Deterministic ranking over the live district catalog and owner data.
/// Scores are internal ordering values and are never shown as factual ratings.
class LiveRecommendationProvider {
  const LiveRecommendationProvider();

  List<RankedRecommendation> rank({
    required List<DistrictModel> districts,
    required Set<String> visitedDistrictIds,
    required RecommendationFilters preferences,
    JourneyDna? journeyDna,
  }) {
    final preferred = preferences.experiences
        .map((value) => value.toLowerCase())
        .toSet();
    final dnaCategories = journeyDna?.scores.entries
        .where((entry) => entry.value > 0)
        .map((entry) => entry.key.toLowerCase())
        .toSet() ?? const <String>{};
    final candidates = districts
        .where((district) => district.id.trim().isNotEmpty && district.name.trim().isNotEmpty)
        .where((district) => !visitedDistrictIds.contains(district.id))
        .toList();
    candidates.sort((left, right) {
      final scoreOrder = _score(right, preferred, dnaCategories, visitedDistrictIds)
          .compareTo(_score(left, preferred, dnaCategories, visitedDistrictIds));
      return scoreOrder != 0 ? scoreOrder : left.id.compareTo(right.id);
    });
    return candidates
        .map((district) => RankedRecommendation(
              district: district,
              reasons: reasons(district: district, preferences: preferences, journeyDna: journeyDna),
            ))
        .toList();
  }

  int _score(DistrictModel district, Set<String> preferred, Set<String> dna, Set<String> visited) {
    final categories = district.experienceTypes.map((value) => value.toLowerCase()).toSet();
    return (visited.contains(district.id) ? -100 : 0) +
        preferred.intersection(categories).length * 4 +
        dna.intersection(categories).length * 2 +
        (district.lessExplored == true ? 1 : 0);
  }

  List<String> reasons({required DistrictModel district, required RecommendationFilters preferences, JourneyDna? journeyDna}) {
    final categories = district.experienceTypes.toSet();
    final normalizedCategories = categories.map((value) => value.toLowerCase()).toSet();
    final reasons = <String>[];
    for (final interest in preferences.experiences) {
      if (normalizedCategories.contains(interest.toLowerCase())) {
        reasons.add('Matches your interest in $interest.');
      }
    }
    final dna = journeyDna;
    if (dna != null) {
      for (final category in categories) {
        final score = dna.scores.entries
            .where((entry) => entry.key.toLowerCase() == category.toLowerCase())
            .fold<int>(0, (value, entry) => value + entry.value);
        if (score > 0 && !reasons.any((reason) => reason.toLowerCase().contains(category.toLowerCase()))) {
          reasons.add('Fits your $category travel style.');
        }
      }
    }
    if (reasons.isEmpty) reasons.add('Explore a district you have not visited.');
    return reasons;
  }
}
