import 'dart:math' as math;

import '../data/nepal_district_boundaries.dart';
import '../data/verified_district_coordinates.dart';
import '../models/route_estimate.dart';

/// Produces road-distance and travel-time estimates for supported routes.
///
/// The route endpoints are verified from surveyed district boundary centers.
/// The estimate applies a conservative road-detour factor to the great-circle
/// distance and an average road speed, so it can be shown without claiming
/// live traffic or turn-by-turn navigation data.
class RouteEstimateService {
  const RouteEstimateService({this.loadBoundaries});

  final Future<List<DistrictBoundary>> Function()? loadBoundaries;

  static const double _earthRadiusKm = 6371.0088;
  static const double roadDetourFactor = 1.3;
  static const List<TransportMode> supportedModes = TransportMode.values;

  Future<Map<String, GeoCoordinate>> loadVerifiedDistrictCoordinates() async {
    if (loadBoundaries == null) return verifiedDistrictCoordinates;
    final boundaries = await loadBoundaries!();
    return {
      for (final boundary in boundaries)
        if (GeoCoordinate(
          latitude: boundary.center.latitude,
          longitude: boundary.center.longitude,
        ).isInNepal)
          boundary.id: GeoCoordinate(
            latitude: boundary.center.latitude,
            longitude: boundary.center.longitude,
          ),
    };
  }

  Future<RouteEstimate?> estimateBetweenDistricts(
    String originDistrictId,
    String destinationDistrictId, {
    TransportMode mode = TransportMode.car,
  }) async {
    if (originDistrictId == destinationDistrictId) return null;
    final centers = await loadVerifiedDistrictCoordinates();
    final origin = centers[originDistrictId];
    final destination = centers[destinationDistrictId];
    if (origin == null || destination == null) return null;
    return estimate(origin: origin, destination: destination, mode: mode);
  }

  /// Returns null when either coordinate is not a supported verified point.
  static RouteEstimate? estimate({
    required GeoCoordinate origin,
    required GeoCoordinate destination,
    TransportMode mode = TransportMode.car,
  }) {
    if (!origin.isInNepal || !destination.isInNepal) return null;
    final straightLineKm = _greatCircleKm(origin, destination);
    if (straightLineKm <= 0) return null;
    final roadDistanceKm = straightLineKm * roadDetourFactor;
    final minutes = math.max(
      1,
      (roadDistanceKm / mode.averageSpeedKmh * 60).round(),
    );
    return RouteEstimate(
      origin: origin,
      destination: destination,
      roadDistanceKm: roadDistanceKm,
      estimatedDuration: Duration(minutes: minutes),
      mode: mode,
    );
  }

  static double _greatCircleKm(GeoCoordinate from, GeoCoordinate to) {
    double radians(double degrees) => degrees * math.pi / 180;
    final latitudeDelta = radians(to.latitude - from.latitude);
    final longitudeDelta = radians(to.longitude - from.longitude);
    final fromLatitude = radians(from.latitude);
    final toLatitude = radians(to.latitude);
    final a =
        math.sin(latitudeDelta / 2) * math.sin(latitudeDelta / 2) +
        math.cos(fromLatitude) *
            math.cos(toLatitude) *
            math.sin(longitudeDelta / 2) *
            math.sin(longitudeDelta / 2);
    return _earthRadiusKm * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  }
}
