import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_boundaries.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/recommendation_filters.dart';
import 'package:myyatra/models/route_estimate.dart';
import 'package:myyatra/screens/recommendations/yatra_planner_screen.dart';
import 'package:myyatra/services/route_estimate_service.dart';

DistrictModel _district(String id) => DistrictModel(
  id: id,
  name: id,
  province: 'Bagmati',
  description: '',
  experienceTypes: const ['Nature'],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<DistrictBoundary> boundaries;
  setUpAll(() async {
    boundaries = await NepalDistrictBoundaries.load();
  });

  test('supported route estimates road distance and travel time', () {
    const kathmandu = GeoCoordinate(latitude: 27.7172, longitude: 85.3240);
    const pokhara = GeoCoordinate(latitude: 28.2096, longitude: 83.9856);
    final route = RouteEstimateService.estimate(
      origin: kathmandu,
      destination: pokhara,
    );
    expect(route, isNotNull);
    expect(route!.roadDistanceKm, greaterThan(100));
    expect(route.roadDistanceKm, lessThan(300));
    expect(route.estimatedDuration.inMinutes, greaterThan(60));
    expect(route.distanceLabel, endsWith(' km'));
    expect(route.durationLabel, contains('hr'));
  });

  test('unsupported coordinates return no route estimate', () {
    const kathmandu = GeoCoordinate(latitude: 27.7172, longitude: 85.3240);
    const london = GeoCoordinate(latitude: 51.5074, longitude: -0.1278);
    expect(
      RouteEstimateService.estimate(origin: kathmandu, destination: london),
      isNull,
    );
    expect(
      RouteEstimateService.estimate(
        origin: const GeoCoordinate(latitude: 200, longitude: 85),
        destination: kathmandu,
      ),
      isNull,
    );
  });

  test('verified district centers produce a route between districts', () async {
    final service = RouteEstimateService(
      loadBoundaries: () async => boundaries,
    );
    final route = await service.estimateBetweenDistricts('kathmandu', 'kaski');
    expect(route, isNotNull);
    expect(route!.roadDistanceKm, greaterThan(0));
    expect(
      await service.estimateBetweenDistricts('kathmandu', 'kathmandu'),
      isNull,
    );
    expect(
      await service.estimateBetweenDistricts('kathmandu', 'unknown'),
      isNull,
    );
  });

  testWidgets('planner shows route km and travel time for selected origin', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: YatraPlannerScreen(
          watchRanked: () => Stream.value([
            RankedRecommendation(district: _district('kaski')),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final origin = find.byType(DropdownButtonFormField<String>).first;
    await tester.ensureVisible(origin);
    await tester.tap(origin);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Kathmandu'),
      180,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text('Kathmandu').last);
    await tester.pumpAndSettle();

    final findYatra = find.text('Find My Yatra');
    await tester.ensureVisible(findYatra);
    await tester.tap(findYatra);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('route-estimate-kaski')), findsOneWidget);
    expect(find.textContaining(' km'), findsWidgets);
    expect(
      find.textContaining(RegExp(r'\d+ hr'), findRichText: true),
      findsWidgets,
    );
  });
}
