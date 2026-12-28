import '../data/nepal_district_directory.dart';
import 'district_visit_model.dart';

/// A district challenge the user can work toward by recording visits.
///
/// Static challenges cover provinces, while generated challenges target an
/// exploration gap and carry the districts that satisfy it.
class DistrictChallenge {
  const DistrictChallenge({
    required this.id,
    required this.title,
    required this.description,
    required this.province,
    required this.target,
    this.experienceType,
    this.districtIds = const {},
    this.distinctProvinces = false,
  });

  final String id;
  final String title;
  final String description;
  final String province;
  final int target;

  /// The experience gap this challenge targets, when generated from gaps.
  final String? experienceType;

  /// Districts whose visits count toward this challenge.
  final Set<String> districtIds;

  /// Whether progress counts distinct provinces rather than districts.
  final bool distinctProvinces;

  int progress(Iterable<DistrictVisitModel> visits) {
    if (distinctProvinces) {
      return visits
          .map((visit) => NepalDistrictDirectory.byId(visit.districtId)?.province)
          .whereType<String>()
          .toSet()
          .length;
    }
    if (districtIds.isNotEmpty) {
      return visits
          .map((visit) => visit.districtId)
          .where(districtIds.contains)
          .toSet()
          .length;
    }
    return visits
        .map((visit) => NepalDistrictDirectory.byId(visit.districtId))
        .where((district) => district?.province == province)
        .length;
  }

  static const all = [
    DistrictChallenge(
      id: 'bagmati-explorer',
      title: 'Bagmati Explorer',
      description: 'Visit 3 districts in Bagmati Province.',
      province: 'Bagmati',
      target: 3,
    ),
    DistrictChallenge(
      id: 'gandaki-trail',
      title: 'Gandaki Trail',
      description: 'Visit 3 districts in Gandaki Province.',
      province: 'Gandaki',
      target: 3,
    ),
    DistrictChallenge(
      id: 'koshi-discovery',
      title: 'Koshi Discovery',
      description: 'Visit 3 districts in Koshi Province.',
      province: 'Koshi',
      target: 3,
    ),
    DistrictChallenge(
      id: 'province-hopper',
      title: 'Province Hopper',
      description: 'Visit districts in 3 different provinces.',
      province: '',
      target: 3,
      distinctProvinces: true,
    ),
  ];
}
