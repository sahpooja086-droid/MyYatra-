import 'dart:math' as math;

import '../data/nepal_district_boundaries.dart';

/// Straight-line distances between district centres.
///
/// The values are approximations for filtering and ranking; they are not road
/// distances.
class DistrictDistance {
  DistrictDistance._();

  static const double _earthRadiusKm = 6371.0088;

  static double kilometersBetween(DistrictCenter from, DistrictCenter to) {
    final latitudeDelta = _radians(to.latitude - from.latitude);
    final longitudeDelta = _radians(to.longitude - from.longitude);
    final fromLatitude = _radians(from.latitude);
    final toLatitude = _radians(to.latitude);
    final a =
        math.sin(latitudeDelta / 2) * math.sin(latitudeDelta / 2) +
        math.cos(fromLatitude) *
            math.cos(toLatitude) *
            math.sin(longitudeDelta / 2) *
            math.sin(longitudeDelta / 2);
    return _earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }

  static double _radians(double degrees) => degrees * math.pi / 180;
}
