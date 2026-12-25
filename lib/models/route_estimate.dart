/// A verified WGS84 coordinate used for route estimates.
class GeoCoordinate {
  const GeoCoordinate({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  bool get isValid =>
      latitude.isFinite &&
      longitude.isFinite &&
      latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;

  /// Coordinates inside Nepal's supported route area.
  bool get isInNepal =>
      isValid &&
      latitude >= 26 &&
      latitude <= 31 &&
      longitude >= 80 &&
      longitude <= 89;
}

/// Transport modes supported by the route estimator.
///
/// Each mode has a conservative average road speed in km/h. Estimates are
/// derived from verified district coordinates, not live routing data.
enum TransportMode {
  bus(label: 'Bus', averageSpeedKmh: 30),
  car(label: 'Car', averageSpeedKmh: 35),
  motorcycle(label: 'Motorcycle', averageSpeedKmh: 45),
  walking(label: 'Walking', averageSpeedKmh: 5);

  const TransportMode({required this.label, required this.averageSpeedKmh});

  final String label;
  final double averageSpeedKmh;
}

/// A verified place that can be considered as a stop along a route.
class RouteStopCandidate {
  const RouteStopCandidate({
    required this.id,
    required this.name,
    required this.location,
    required this.coordinate,
  });

  final String id;
  final String name;
  final String location;
  final GeoCoordinate coordinate;
}

/// A verified stop close to the route, ordered by distance from the origin.
class RouteStop {
  const RouteStop({
    required this.id,
    required this.name,
    required this.location,
    required this.coordinate,
    required this.distanceAlongRouteKm,
  });

  final String id;
  final String name;
  final String location;
  final GeoCoordinate coordinate;
  final double distanceAlongRouteKm;

  String get distanceLabel =>
      '${distanceAlongRouteKm.toStringAsFixed(1)} km along route';

  String get coordinatesLabel =>
      '${coordinate.latitude.toStringAsFixed(4)}, '
      '${coordinate.longitude.toStringAsFixed(4)}';
}

/// Estimated road route between two verified coordinates.
class RouteEstimate {
  const RouteEstimate({
    required this.origin,
    required this.destination,
    required this.roadDistanceKm,
    required this.estimatedDuration,
    this.mode = TransportMode.car,
    this.stops = const [],
  });

  final GeoCoordinate origin;
  final GeoCoordinate destination;
  final double roadDistanceKm;
  final Duration estimatedDuration;
  final TransportMode mode;
  final List<RouteStop> stops;

  String get distanceLabel => '${roadDistanceKm.toStringAsFixed(1)} km';

  String get durationLabel {
    final totalMinutes = estimatedDuration.inMinutes;
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours == 0) return '$minutes min';
    if (minutes == 0) return '$hours hr';
    return '$hours hr $minutes min';
  }

  String get summary => '$distanceLabel • $durationLabel';
}
