import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';

import 'nepal_district_directory.dart';

/// Approximate geographic centre of a district, in WGS84 degrees.
class DistrictCenter {
  const DistrictCenter({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;
}

class NepalDistrictBoundaries {
  NepalDistrictBoundaries._(this._regions, this._bounds, this._centers);

  static const asset = 'assets/maps/nepal_district_boundaries.json';
  final Map<String, List<List<Offset>>> _regions;
  final Rect _bounds;
  final Map<String, DistrictCenter> _centers;

  DistrictCenter? centerOf(String districtId) => _centers[districtId];

  static Future<NepalDistrictBoundaries> load() async {
    final raw =
        jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;
    if (raw.length != NepalDistrictDirectory.districts.length ||
        raw.keys.any((id) => NepalDistrictDirectory.byId(id) == null)) {
      throw const FormatException(
        'District geometry does not match the directory.',
      );
    }
    final regions = <String, List<List<Offset>>>{};
    final centers = <String, DistrictCenter>{};
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final entry in raw.entries) {
      final rings = <List<Offset>>[];
      var longitudeSum = 0.0;
      var latitudeSum = 0.0;
      var pointCount = 0;
      for (final ring in entry.value as List<dynamic>) {
        final points = <Offset>[];
        for (final pair in ring as List<dynamic>) {
          final coordinate = pair as List<dynamic>;
          final longitude = (coordinate[0] as num).toDouble();
          final latitude = (coordinate[1] as num).toDouble();
          if (!(longitude >= 80 &&
              longitude <= 89 &&
              latitude >= 26 &&
              latitude <= 31)) {
            throw const FormatException('District coordinate outside Nepal.');
          }
          // Approximate horizontal longitude scale at Nepal's latitude.
          final point = Offset(longitude * 0.88, -latitude);
          points.add(point);
          longitudeSum += longitude;
          latitudeSum += latitude;
          pointCount++;
          left = math.min(left, point.dx);
          right = math.max(right, point.dx);
          top = math.min(top, point.dy);
          bottom = math.max(bottom, point.dy);
        }
        if (points.length < 4 || points.first != points.last) {
          throw const FormatException('Invalid district polygon ring.');
        }
        rings.add(points);
      }
      if (rings.isEmpty || pointCount == 0) {
        throw const FormatException('Missing district polygon.');
      }
      regions[entry.key] = rings;
      centers[entry.key] = DistrictCenter(
        latitude: latitudeSum / pointCount,
        longitude: longitudeSum / pointCount,
      );
    }
    return NepalDistrictBoundaries._(
      regions,
      Rect.fromLTRB(left, top, right, bottom),
      centers,
    );
  }

  Map<String, Path> project(Size size) {
    if (size.isEmpty) return {};
    final scale =
        math.min(size.width / _bounds.width, size.height / _bounds.height) *
        0.94;
    final center = Offset(size.width / 2, size.height / 2);
    return {
      for (final entry in _regions.entries)
        entry.key: Path()
          ..fillType = PathFillType.evenOdd
          ..addPath(_projectRings(entry.value, center, scale), Offset.zero),
    };
  }

  Path _projectRings(List<List<Offset>> rings, Offset center, double scale) {
    final path = Path();
    for (final ring in rings) {
      path.addPolygon(
        ring.map((point) => center + (point - _bounds.center) * scale).toList(),
        true,
      );
    }
    return path;
  }
}
