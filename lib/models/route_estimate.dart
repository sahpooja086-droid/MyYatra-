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

/// Estimated road route between two verified coordinates.
class RouteEstimate {
  const RouteEstimate({
    required this.origin,
    required this.destination,
    required this.roadDistanceKm,
    required this.estimatedDuration,
  });

  final GeoCoordinate origin;
  final GeoCoordinate destination;
  final double roadDistanceKm;
  final Duration estimatedDuration;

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
