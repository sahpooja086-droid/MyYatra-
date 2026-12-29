import 'dart:math' as math;

import '../data/nepal_district_boundaries.dart';
import '../data/nepal_district_directory.dart';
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
  static const int maxNearbyStops = 5;
  static const double nearbyStopCorridorKm = 35;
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
    return estimate(
      origin: origin,
      destination: destination,
      mode: mode,
      stops: [
        for (final entry in centers.entries)
          if (entry.key != originDistrictId &&
              entry.key != destinationDistrictId)
            _districtStopCandidate(entry.key, entry.value),
      ],
    );
  }

  static RouteStopCandidate _districtStopCandidate(
    String id,
    GeoCoordinate coordinate,
  ) {
    final district = NepalDistrictDirectory.byId(id);
    return RouteStopCandidate(
      id: id,
      name: district?.name ?? id,
      location: district == null
          ? id
          : '${district.name}, ${district.province}',
      coordinate: coordinate,
    );
  }

  /// Returns null when either coordinate is not a supported verified point.
  ///
  /// [waypoints] are added along the route in order and increase the total
  /// distance and travel time. [stops] supply verified nearby stops that are
  /// listed when close to the calculated route without changing its distance.
  static RouteEstimate? estimate({
    required GeoCoordinate origin,
    required GeoCoordinate destination,
    TransportMode mode = TransportMode.car,
    Iterable<RouteStopCandidate> stops = const [],
    Iterable<RouteStopCandidate> waypoints = const [],
  }) {
    if (!origin.isInNepal || !destination.isInNepal) return null;
    final straightLineKm = _greatCircleKm(origin, destination);
    if (straightLineKm <= 0) return null;

    final activeWaypoints = <RouteStopCandidate>[];
    final waypointIds = <String>{};
    final waypointCoordinates = <GeoCoordinate>[origin];
    for (final waypoint in waypoints) {
      final coordinate = waypoint.coordinate;
      if (!coordinate.isInNepal) continue;
      if (_sameCoordinate(coordinate, origin) ||
          _sameCoordinate(coordinate, destination) ||
          !waypointIds.add(waypoint.id)) {
        continue;
      }
      if (waypointCoordinates.any(
        (existing) => _sameCoordinate(existing, coordinate),
      )) {
        continue;
      }
      activeWaypoints.add(waypoint);
      waypointCoordinates.add(coordinate);
    }

    final selectedStops = <RouteStop>[];
    var roadDistanceKm = 0.0;
    var previous = origin;
    for (final waypoint in activeWaypoints) {
      final segmentStraightKm = _greatCircleKm(previous, waypoint.coordinate);
      if (segmentStraightKm <= 0) continue;
      roadDistanceKm += segmentStraightKm * roadDetourFactor;
      selectedStops.add(
        RouteStop(
          id: waypoint.id,
          name: waypoint.name,
          location: waypoint.location,
          coordinate: waypoint.coordinate,
          distanceAlongRouteKm: roadDistanceKm,
        ),
      );
      previous = waypoint.coordinate;
    }
    final finalStraightKm = _greatCircleKm(previous, destination);
    if (finalStraightKm <= 0) return null;
    roadDistanceKm += finalStraightKm * roadDetourFactor;
    final minutes = math.max(
      1,
      (roadDistanceKm / mode.averageSpeedKmh * 60).round(),
    );

    final nearbyCandidates = [
      for (final candidate in stops)
        if (!waypointIds.contains(candidate.id)) candidate,
    ];
    final nearbyStops = <RouteStop>[];
    final seenNearbyIds = <String>{};
    var segmentStart = origin;
    var distanceOffsetKm = 0.0;
    final routePoints = [
      for (final waypoint in activeWaypoints) waypoint.coordinate,
      destination,
    ];
    for (final segmentEnd in routePoints) {
      final segmentStraightKm = _greatCircleKm(segmentStart, segmentEnd);
      if (segmentStraightKm <= 0) continue;
      final segmentRoadKm = segmentStraightKm * roadDetourFactor;
      final segmentStops = findStopsAlongRoute(
        origin: segmentStart,
        destination: segmentEnd,
        roadDistanceKm: segmentRoadKm,
        candidates: nearbyCandidates,
      );
      for (final stop in segmentStops) {
        if (!seenNearbyIds.add(stop.id)) continue;
        nearbyStops.add(
          RouteStop(
            id: stop.id,
            name: stop.name,
            location: stop.location,
            coordinate: stop.coordinate,
            distanceAlongRouteKm: distanceOffsetKm + stop.distanceAlongRouteKm,
          ),
        );
      }
      distanceOffsetKm += segmentRoadKm;
      segmentStart = segmentEnd;
    }

    final routeStops = [...selectedStops, ...nearbyStops.take(maxNearbyStops)]
      ..sort((a, b) {
        final byDistance = a.distanceAlongRouteKm.compareTo(
          b.distanceAlongRouteKm,
        );
        if (byDistance != 0) return byDistance;
        final aSelected = waypointIds.contains(a.id);
        final bSelected = waypointIds.contains(b.id);
        if (aSelected == bSelected) return a.id.compareTo(b.id);
        return aSelected ? -1 : 1;
      });
    return RouteEstimate(
      origin: origin,
      destination: destination,
      roadDistanceKm: roadDistanceKm,
      estimatedDuration: Duration(minutes: minutes),
      mode: mode,
      stops: routeStops,
    );
  }

  /// Selects verified stops close to the route corridor, ordered by their
  /// estimated distance from the origin. Stops behind the origin, beyond the
  /// destination, or far from the route are excluded.
  static List<RouteStop> findStopsAlongRoute({
    required GeoCoordinate origin,
    required GeoCoordinate destination,
    required double roadDistanceKm,
    Iterable<RouteStopCandidate> candidates = const [],
  }) {
    if (!origin.isValid || !destination.isValid || roadDistanceKm <= 0) {
      return const [];
    }
    final straightLineKm = _greatCircleKm(origin, destination);
    if (straightLineKm <= 0) return const [];
    final corridorKm = math.max(
      25.0,
      math.min(nearbyStopCorridorKm, straightLineKm * 0.25),
    );
    final originX = 0.0;
    final originY = 0.0;
    final destinationX =
        (destination.longitude - origin.longitude) *
        111.320 *
        math.cos(
          ((origin.latitude + destination.latitude) / 2) * math.pi / 180,
        );
    final destinationY = (destination.latitude - origin.latitude) * 110.574;
    final vectorX = destinationX - originX;
    final vectorY = destinationY - originY;
    final lengthSquared = vectorX * vectorX + vectorY * vectorY;
    if (lengthSquared <= 0) return const [];

    final found =
        <({RouteStop stop, double distanceAlongKm, double offsetKm})>[];
    final seen = <String>{};
    for (final candidate in candidates) {
      final point = candidate.coordinate;
      if (!point.isValid || !seen.add(candidate.id)) continue;
      if (_sameCoordinate(point, origin) ||
          _sameCoordinate(point, destination)) {
        continue;
      }
      final pointX =
          (point.longitude - origin.longitude) *
          111.320 *
          math.cos(
            ((origin.latitude + destination.latitude) / 2) * math.pi / 180,
          );
      final pointY = (point.latitude - origin.latitude) * 110.574;
      final relativeX = pointX - originX;
      final relativeY = pointY - originY;
      final projection =
          (relativeX * vectorX + relativeY * vectorY) / lengthSquared;
      if (projection <= 0 || projection >= 1) continue;
      final nearestX = vectorX * projection;
      final nearestY = vectorY * projection;
      final offsetKm = math.sqrt(
        math.pow(relativeX - nearestX, 2) + math.pow(relativeY - nearestY, 2),
      );
      if (offsetKm > corridorKm) continue;
      found.add((
        stop: RouteStop(
          id: candidate.id,
          name: candidate.name,
          location: candidate.location,
          coordinate: point,
          distanceAlongRouteKm: projection * roadDistanceKm,
        ),
        distanceAlongKm: projection * roadDistanceKm,
        offsetKm: offsetKm,
      ));
    }
    found.sort((a, b) {
      final byDistance = a.distanceAlongKm.compareTo(b.distanceAlongKm);
      return byDistance == 0 ? a.offsetKm.compareTo(b.offsetKm) : byDistance;
    });
    return [for (final entry in found.take(maxNearbyStops)) entry.stop];
  }

  static bool _sameCoordinate(GeoCoordinate a, GeoCoordinate b) =>
      (a.latitude - b.latitude).abs() < 1e-9 &&
      (a.longitude - b.longitude).abs() < 1e-9;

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
