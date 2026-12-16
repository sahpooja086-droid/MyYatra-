import '../data/nepal_district_directory.dart';

/// How much of a province the current traveller has explored.
enum ProvinceProgressLevel {
  /// No district in the province has been visited.
  notStarted,

  /// Some districts were visited, but fewer than half.
  inProgress,

  /// At least half of the districts were visited.
  wellExplored,
}

/// Visited district progress for one Nepali province.
class ProvinceProgress {
  const ProvinceProgress({
    required this.province,
    required this.districts,
    required this.visitedDistrictIds,
  });

  factory ProvinceProgress.fromDistrictIds({
    required String province,
    required List<NepalDistrict> districts,
    required Set<String> visitedIds,
  }) {
    final districtIds = {for (final district in districts) district.id};
    return ProvinceProgress(
      province: province,
      districts: List.unmodifiable(districts),
      visitedDistrictIds: Set.unmodifiable(
        visitedIds.intersection(districtIds),
      ),
    );
  }

  final String province;
  final List<NepalDistrict> districts;
  final Set<String> visitedDistrictIds;

  int get totalCount => districts.length;
  int get visitedCount => visitedDistrictIds.length;
  int get unvisitedCount => totalCount - visitedCount;

  double get fraction => totalCount == 0 ? 0 : visitedCount / totalCount;
  int get percentage => (fraction * 100).round();

  bool get isComplete => totalCount > 0 && visitedCount >= totalCount;

  List<NepalDistrict> get visitedDistricts => List.unmodifiable(
    districts.where((district) => visitedDistrictIds.contains(district.id)),
  );

  List<NepalDistrict> get unvisitedDistricts => List.unmodifiable(
    districts.where((district) => !visitedDistrictIds.contains(district.id)),
  );

  ProvinceProgressLevel get level {
    if (visitedCount == 0) return ProvinceProgressLevel.notStarted;
    if (percentage < 50) return ProvinceProgressLevel.inProgress;
    return ProvinceProgressLevel.wellExplored;
  }
}
