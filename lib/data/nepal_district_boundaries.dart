import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

/// One polygon part of a district boundary.
///
/// GeoJSON polygons can have holes, so [outer] is the main ring and [holes]
/// are interior rings that should be excluded.
class DistrictPolygonPart {
  const DistrictPolygonPart({required this.outer, required this.holes});

  final List<LatLng> outer;
  final List<List<LatLng>> holes;
}

/// A single district boundary loaded from the bundled GeoJSON asset.
class DistrictBoundary {
  const DistrictBoundary({
    required this.id,
    required this.name,
    required this.province,
    required this.parts,
    required this.center,
  });

  final String id;
  final String name;
  final String province;
  final List<DistrictPolygonPart> parts;
  final LatLng center;

  /// Returns true when [point] falls inside any polygon part (and not in a
  /// hole), using the even-odd ray-casting algorithm on the WGS84 plane.
  bool contains(LatLng point) {
    for (final part in parts) {
      if (!_pointInRing(point.longitude, point.latitude, part.outer)) {
        continue;
      }
      var inHole = false;
      for (final hole in part.holes) {
        if (_pointInRing(point.longitude, point.latitude, hole)) {
          inHole = true;
          break;
        }
      }
      if (!inHole) return true;
    }
    return false;
  }
}

/// Loads and parses the bundled Nepal district boundary GeoJSON.
///
/// Source: LocalBoundaries (oknp.org) "All Nepal (77 districts)" dataset,
/// https://localboundries.oknp.org/data/district/nepal.geojson, licensed under
/// CC BY 4.0. The boundaries (WGS84/EPSG:4326) are derived by dissolving
/// official local-level boundaries, so they are real surveyed geometry rather
/// than hand-drawn approximations. The asset was normalised offline to attach
/// stable `id` slugs and province names that match [NepalDistrictDirectory].
class NepalDistrictBoundaries {
  NepalDistrictBoundaries._();

  static const String assetPath = 'assets/geojson/nepal_districts.geojson';

  static Future<List<DistrictBoundary>> load({AssetBundle? bundle}) async {
    final raw = await (bundle ?? rootBundle).loadString(assetPath);
    return parse(raw);
  }

  static List<DistrictBoundary> parse(String raw) {
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final features = decoded['features'] as List<dynamic>;
    final result = <DistrictBoundary>[];
    for (final feature in features) {
      final map = feature as Map<String, dynamic>;
      final properties = map['properties'] as Map<String, dynamic>;
      final geometry = map['geometry'] as Map<String, dynamic>;
      final parts = _parseGeometry(geometry);
      if (parts.isEmpty) continue;
      result.add(
        DistrictBoundary(
          id: properties['id'] as String,
          name: properties['name'] as String,
          province: properties['province'] as String,
          parts: parts,
          center: _centerOf(parts),
        ),
      );
    }
    return result;
  }

  static List<DistrictPolygonPart> _parseGeometry(Map<String, dynamic> geometry) {
    final type = geometry['type'];
    final coordinates = geometry['coordinates'] as List<dynamic>;
    if (type == 'Polygon') {
      return [_parsePolygon(coordinates)];
    }
    if (type == 'MultiPolygon') {
      return [
        for (final polygon in coordinates)
          _parsePolygon(polygon as List<dynamic>),
      ];
    }
    return const [];
  }

  static DistrictPolygonPart _parsePolygon(List<dynamic> rings) {
    final outer = _parseRing(rings.first as List<dynamic>);
    final holes = <List<LatLng>>[
      for (var i = 1; i < rings.length; i++) _parseRing(rings[i] as List<dynamic>),
    ];
    return DistrictPolygonPart(outer: outer, holes: holes);
  }

  static List<LatLng> _parseRing(List<dynamic> ring) {
    return [
      for (final point in ring.cast<List<dynamic>>())
        LatLng(
          (point[1] as num).toDouble(),
          (point[0] as num).toDouble(),
        ),
    ];
  }

  static LatLng _centerOf(List<DistrictPolygonPart> parts) {
    var minLat = double.infinity;
    var maxLat = -double.infinity;
    var minLng = double.infinity;
    var maxLng = -double.infinity;
    for (final part in parts) {
      for (final point in part.outer) {
        if (point.latitude < minLat) minLat = point.latitude;
        if (point.latitude > maxLat) maxLat = point.latitude;
        if (point.longitude < minLng) minLng = point.longitude;
        if (point.longitude > maxLng) maxLng = point.longitude;
      }
    }
    return LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
  }
}

bool _pointInRing(double x, double y, List<LatLng> ring) {
  var inside = false;
  for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    final xi = ring[i].longitude;
    final yi = ring[i].latitude;
    final xj = ring[j].longitude;
    final yj = ring[j].latitude;
    final intersects = ((yi > y) != (yj > y)) &&
        (x < (xj - xi) * (y - yi) / (yj - yi) + xi);
    if (intersects) inside = !inside;
  }
  return inside;
}
