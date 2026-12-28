import '../data/nepal_district_directory.dart';
import '../models/district_challenge_model.dart';
import '../models/district_model.dart';
import '../models/journey_models.dart';

/// Builds district challenges that target the user's current exploration gaps.
///
/// The generator is pure so its output can be tested without Firestore. Every
/// challenge it returns names the gap it was created for, for example a
/// [DistrictChallenge.experienceType] of `Nature` with the districts that offer
/// Nature experiences as its eligible targets.
class DistrictChallengeGenerator {
  const DistrictChallengeGenerator._();

  static List<DistrictChallenge> generate({
    required GapAnalysisModel gaps,
    required Iterable<DistrictModel> districts,
    Iterable<String> visitedDistrictIds = const [],
    int maxChallenges = 3,
  }) {
    if (maxChallenges <= 0) return const [];
    final published = districts
        .where(
          (district) =>
              NepalDistrictDirectory.byId(district.id) != null &&
              district.experienceTypes.isNotEmpty,
        )
        .toList(growable: false);
    final visited = visitedDistrictIds.toSet();
    final challenges = <DistrictChallenge>[];

    for (final category in _gapCategories(gaps)) {
      final matching = published
          .where((district) => district.experienceTypes.contains(category))
          .toList(growable: false);
      if (matching.isEmpty) continue;
      final unvisitedMatching = matching
          .where((district) => !visited.contains(district.id))
          .toList(growable: false);
      final candidates = unvisitedMatching.isNotEmpty
          ? unvisitedMatching
          : matching;
      challenges.add(
        DistrictChallenge(
          id: 'gap-${_slug(category)}',
          title: '$category Explorer',
          description:
              'Visit a district known for $category experiences to close '
              'this gap.',
          province: '',
          target: 1,
          experienceType: category,
          districtIds: candidates.map((district) => district.id).toSet(),
        ),
      );
      if (challenges.length >= maxChallenges) return challenges;
    }

    final unvisitedDistricts = _unvisitedDistrictIds(gaps, published, visited);
    if (unvisitedDistricts.isNotEmpty && challenges.length < maxChallenges) {
      final names = unvisitedDistricts
          .map(
            (id) =>
                published.firstWhere((district) => district.id == id).name,
          )
          .take(3)
          .join(', ');
      challenges.add(
        DistrictChallenge(
          id: 'gap-unvisited-district',
          title: 'New District Explorer',
          description:
              'Visit a district you have not explored yet, such as $names.',
          province: '',
          target: 1,
          districtIds: unvisitedDistricts,
        ),
      );
    }
    return List.unmodifiable(challenges);
  }

  /// Missing categories come first, followed by categories visited less than
  /// the low-visit threshold, lowest count first.
  static List<String> _gapCategories(GapAnalysisModel gaps) {
    final missing = gaps.missingExperienceTypes.toList(growable: false);
    final counts = gaps.experienceVisitCounts;
    if (counts == null) return missing;
    final low = counts.entries
        .where(
          (entry) =>
              entry.value < gaps.lowVisitThreshold &&
              !missing.contains(entry.key),
        )
        .toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return [...missing, ...low.map((entry) => entry.key)];
  }

  static Set<String> _unvisitedDistrictIds(
    GapAnalysisModel gaps,
    List<DistrictModel> published,
    Set<String> visited,
  ) {
    final ids = <String>{};
    for (final name in gaps.unvisitedDistricts) {
      for (final district in published) {
        if (_normalize(district.name) == _normalize(name)) {
          ids.add(district.id);
        }
      }
      final canonical = NepalDistrictDirectory.byName(name);
      if (canonical != null &&
          published.any((district) => district.id == canonical.id) &&
          !visited.contains(canonical.id)) {
        ids.add(canonical.id);
      }
    }
    ids.removeAll(visited);
    return ids;
  }

  static String _normalize(String value) => value.trim().toLowerCase();

  static String _slug(String value) => value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}
