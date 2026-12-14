import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

import 'package:myyatra/data/nepal_district_boundaries.dart';
import 'package:myyatra/data/nepal_district_directory.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<DistrictBoundary> boundaries;

  setUpAll(() async {
    boundaries = await NepalDistrictBoundaries.load();
  });

  test('contains all 77 districts with stable unique IDs', () {
    expect(boundaries, hasLength(77));
    final ids = boundaries.map((d) => d.id).toSet();
    expect(ids, hasLength(77));

    final directoryIds =
        NepalDistrictDirectory.districts.map((d) => d.id).toSet();
    expect(ids, equals(directoryIds));
  });

  test('every district has polygons and a valid center', () {
    for (final district in boundaries) {
      expect(district.parts, isNotEmpty, reason: district.id);
      for (final part in district.parts) {
        expect(part.outer.length, greaterThanOrEqualTo(3),
            reason: district.id);
      }
      expect(district.center.latitude, inInclusiveRange(26.0, 31.0),
          reason: district.id);
      expect(district.center.longitude, inInclusiveRange(79.0, 89.0),
          reason: district.id);
    }
  });

  test('province counts match the official structure', () {
    final counts = <String, int>{};
    for (final district in boundaries) {
      counts[district.province] = (counts[district.province] ?? 0) + 1;
    }
    expect(counts, {
      'Koshi': 14,
      'Madhesh': 8,
      'Bagmati': 13,
      'Gandaki': 11,
      'Lumbini': 12,
      'Karnali': 10,
      'Sudurpashchim': 9,
    });
  });

  test('district names and provinces match the canonical directory', () {
    for (final district in boundaries) {
      final canonical = NepalDistrictDirectory.byId(district.id);
      expect(canonical, isNotNull, reason: district.id);
      expect(canonical!.name, district.name, reason: district.id);
      expect(canonical.province, district.province, reason: district.id);
    }
  });

  test('point-in-polygon identifies the correct district', () {
    DistrictBoundary byId(String id) =>
        boundaries.firstWhere((d) => d.id == id);

    const kathmanduPoint = LatLng(27.7172, 85.3240);
    expect(byId('kathmandu').contains(kathmanduPoint), isTrue);
    expect(byId('lalitpur').contains(kathmanduPoint), isFalse);

    const pokharaPoint = LatLng(28.2096, 83.9856);
    expect(byId('kaski').contains(pokharaPoint), isTrue);
    expect(byId('chitwan').contains(pokharaPoint), isFalse);
  });
}
