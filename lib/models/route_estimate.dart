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

/// Estimated road route between two verified coordinates.
class RouteEstimate {
  const RouteEstimate({
    required this.origin,
    required this.destination,
    required this.roadDistanceKm,
    required this.estimatedDuration,
    this.mode = TransportMode.car,
  });

  final GeoCoordinate origin;
  final GeoCoordinate destination;
  final double roadDistanceKm;
  final Duration estimatedDuration;
  final TransportMode mode;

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
