import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart' hide Path;

import 'nepal_district_directory.dart';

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

  static List<DistrictPolygonPart> _parseGeometry(
    Map<String, dynamic> geometry,
  ) {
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
      for (var i = 1; i < rings.length; i++)
        _parseRing(rings[i] as List<dynamic>),
    ];
    return DistrictPolygonPart(outer: outer, holes: holes);
  }

  static List<LatLng> _parseRing(List<dynamic> ring) {
    return [
      for (final point in ring.cast<List<dynamic>>())
        LatLng((point[1] as num).toDouble(), (point[0] as num).toDouble()),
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
    final intersects =
        ((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi);
    if (intersects) inside = !inside;
  }
  return inside;
}

/// Loads the normalized district outline asset used by the interactive map.
///
/// Coordinates are projected onto a normalized plane so a [Path] can be drawn
/// for every canonical district without depending on a map tile provider.
class NepalDistrictMapBoundaries {
  NepalDistrictMapBoundaries._(this._regions, this._bounds);

  static const asset = 'assets/maps/nepal_district_boundaries.json';
  final Map<String, List<List<Offset>>> _regions;
  final Rect _bounds;

  static Future<NepalDistrictMapBoundaries> load() async {
    final raw =
        jsonDecode(await rootBundle.loadString(asset)) as Map<String, dynamic>;
    if (raw.length != NepalDistrictDirectory.districts.length ||
        raw.keys.any((id) => NepalDistrictDirectory.byId(id) == null)) {
      throw const FormatException(
        'District geometry does not match the directory.',
      );
    }
    final regions = <String, List<List<Offset>>>{};
    var left = double.infinity;
    var top = double.infinity;
    var right = double.negativeInfinity;
    var bottom = double.negativeInfinity;
    for (final entry in raw.entries) {
      final rings = <List<Offset>>[];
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
      if (rings.isEmpty) {
        throw const FormatException('Missing district polygon.');
      }
      regions[entry.key] = rings;
    }
    return NepalDistrictMapBoundaries._(
      regions,
      Rect.fromLTRB(left, top, right, bottom),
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
