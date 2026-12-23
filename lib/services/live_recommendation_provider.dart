import '../models/district_model.dart';
import '../models/journey_dna.dart';
import '../models/journey_models.dart';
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
    GapAnalysisModel? gapAnalysis,
  }) {
    final preferred = preferences.experiences
        .map((value) => value.toLowerCase())
        .toSet();
    final dnaCategories =
        journeyDna?.scores.entries
            .where((entry) => entry.value > 0)
            .map((entry) => entry.key.toLowerCase())
            .toSet() ??
        const <String>{};
    final gapCategories =
        gapAnalysis?.missingExperienceTypes
            .map((value) => value.toLowerCase())
            .toSet() ??
        const <String>{};
    final candidates = districts
        .where(
          (district) =>
              district.id.trim().isNotEmpty && district.name.trim().isNotEmpty,
        )
        .where((district) => !visitedDistrictIds.contains(district.id))
        .toList();
    candidates.sort((left, right) {
      final scoreOrder = _score(
        right,
        preferred,
        dnaCategories,
        gapCategories,
        visitedDistrictIds,
      ).compareTo(
        _score(
          left,
          preferred,
          dnaCategories,
          gapCategories,
          visitedDistrictIds,
        ),
      );
      return scoreOrder != 0 ? scoreOrder : left.id.compareTo(right.id);
    });
    return candidates
        .map(
          (district) => RankedRecommendation(
            district: district,
            estimatedBudget: _estimatedBudget(district),
            seasons: _seasons(district),
            reasons: reasons(
              district: district,
              preferences: preferences,
              journeyDna: journeyDna,
              gapAnalysis: gapAnalysis,
            ),
          ),
        )
        .toList();
  }

  /// Reads only the catalog's explicit estimated-cost range. Ambiguous or
  /// incomplete values stay unavailable instead of being guessed.
  RecommendationBudget? _estimatedBudget(DistrictModel district) {
    final value = district.travelDetails['estimatedCost']?.trim();
    if (value == null ||
        value.isEmpty ||
        value.toLowerCase() ==
            DistrictModel.unavailableInformation.toLowerCase()) {
      return null;
    }
    final matches = RegExp(r'\d[\d,]*').allMatches(value).toList();
    if (matches.length != 2 ||
        !RegExp(r'^(?:to|through|[-–—])$', caseSensitive: false).hasMatch(
          value.substring(matches.first.end, matches.last.start).trim(),
        )) {
      return null;
    }
    final minimum = int.tryParse(matches.first.group(0)!.replaceAll(',', ''));
    final maximum = int.tryParse(matches.last.group(0)!.replaceAll(',', ''));
    if (minimum == null || maximum == null) return null;
    if (minimum < 0 || maximum < minimum) return null;
    return RecommendationBudget(minimumNpr: minimum, maximumNpr: maximum);
  }

  /// Maps catalog bestSeason labels to supported seasons without inferring
  /// values from unrelated text.
  Set<RecommendationSeason> _seasons(DistrictModel district) {
    final value = district.travelDetails['bestSeason']?.toLowerCase().trim();
    if (value == null ||
        value.isEmpty ||
        value == DistrictModel.unavailableInformation.toLowerCase()) {
      return const {};
    }
    const terms = <RecommendationSeason, List<String>>{
      RecommendationSeason.spring: ['spring', 'march', 'april', 'may'],
      RecommendationSeason.summer: ['summer', 'june', 'july', 'august'],
      RecommendationSeason.autumn: [
        'autumn',
        'fall',
        'september',
        'october',
        'november',
      ],
      RecommendationSeason.winter: [
        'winter',
        'december',
        'january',
        'february',
      ],
    };
    return {
      for (final entry in terms.entries)
        if (entry.value.any(
          (term) =>
              RegExp(r'(?:^|[^a-z])' + term + r'(?:$|[^a-z])').hasMatch(value),
        ))
          entry.key,
    };
  }

  int _score(
    DistrictModel district,
    Set<String> preferred,
    Set<String> dna,
    Set<String> gaps,
    Set<String> visited,
  ) {
    final categories = district.experienceTypes
        .map((value) => value.toLowerCase())
        .toSet();
    return (visited.contains(district.id) ? -100 : 0) +
        preferred.intersection(categories).length * 4 +
        gaps.intersection(categories).length * 3 +
        dna.intersection(categories).length * 2 +
        (district.lessExplored == true ? 1 : 0);
  }

  List<String> reasons({
    required DistrictModel district,
    required RecommendationFilters preferences,
    JourneyDna? journeyDna,
    GapAnalysisModel? gapAnalysis,
  }) {
    final categories = district.experienceTypes.toSet();
    final normalizedCategories = categories
        .map((value) => value.toLowerCase())
        .toSet();
    final reasons = <String>[];
    bool explainsCategory(String category) => reasons.any(
      (reason) => reason.toLowerCase().contains(category.toLowerCase()),
    );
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
        if (score > 0 && !explainsCategory(category)) {
          reasons.add('Fits your $category travel style.');
        }
      }
    }
    final gapCategories = gapAnalysis?.missingExperienceTypes
        .map((value) => value.toLowerCase())
        .toSet();
    if (gapCategories != null) {
      for (final category in categories) {
        if (gapCategories.contains(category.toLowerCase()) &&
            !explainsCategory(category)) {
          reasons.add(
            'Adds the $category experiences missing from your journey.',
          );
        }
      }
    }
    if (reasons.isEmpty) {
      reasons.add('Explore a district you have not visited.');
    }
    return reasons;
  }
}
