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

  test(
    'verified stops near the route are listed with location and distance',
    () {
      const origin = GeoCoordinate(latitude: 27.7, longitude: 85.3);
      const destination = GeoCoordinate(latitude: 27.7, longitude: 85.8);
      final route = RouteEstimateService.estimate(
        origin: origin,
        destination: destination,
        stops: const [
          RouteStopCandidate(
            id: 'near',
            name: 'Near Stop',
            location: 'Near, Bagmati',
            coordinate: GeoCoordinate(latitude: 27.72, longitude: 85.6),
          ),
          RouteStopCandidate(
            id: 'mid',
            name: 'Mid Stop',
            location: 'Mid, Bagmati',
            coordinate: GeoCoordinate(latitude: 27.7, longitude: 85.55),
          ),
          RouteStopCandidate(
            id: 'far',
            name: 'Far Stop',
            location: 'Far, Gandaki',
            coordinate: GeoCoordinate(latitude: 28.2, longitude: 85.55),
          ),
          RouteStopCandidate(
            id: 'beyond',
            name: 'Beyond Stop',
            location: 'Beyond, Koshi',
            coordinate: GeoCoordinate(latitude: 27.7, longitude: 85.9),
          ),
        ],
      );
      expect(route, isNotNull);
      expect(route!.stops.map((stop) => stop.id), ['mid', 'near']);
      expect(route.stops.first.location, 'Mid, Bagmati');
      expect(route.stops.first.distanceAlongRouteKm, greaterThan(0));
      expect(
        route.stops.first.distanceAlongRouteKm,
        lessThan(route.stops.last.distanceAlongRouteKm),
      );
      expect(
        route.stops.last.distanceAlongRouteKm,
        lessThan(route.roadDistanceKm),
      );
      expect(route.stops.first.distanceLabel, contains('km along route'));
    },
  );

  test('adding and removing a waypoint recalculates distance and time', () {
    const origin = GeoCoordinate(latitude: 27.7, longitude: 85.3);
    const destination = GeoCoordinate(latitude: 27.7, longitude: 85.8);
    const waypoint = RouteStopCandidate(
      id: 'side-stop',
      name: 'Side Stop',
      location: 'Side, Bagmati',
      coordinate: GeoCoordinate(latitude: 27.9, longitude: 85.55),
    );
    final direct = RouteEstimateService.estimate(
      origin: origin,
      destination: destination,
    )!;
    final withStop = RouteEstimateService.estimate(
      origin: origin,
      destination: destination,
      waypoints: const [waypoint],
    )!;
    expect(withStop.roadDistanceKm, greaterThan(direct.roadDistanceKm));
    expect(
      withStop.estimatedDuration.inMinutes,
      greaterThan(direct.estimatedDuration.inMinutes),
    );
    expect(withStop.stops.any((stop) => stop.id == 'side-stop'), isTrue);
    final removed = RouteEstimateService.estimate(
      origin: origin,
      destination: destination,
      waypoints: const [],
    )!;
    expect(removed.roadDistanceKm, direct.roadDistanceKm);
    expect(removed.estimatedDuration, direct.estimatedDuration);
  });

  test('verified district route includes nearby stops', () async {
    final service = RouteEstimateService(
      loadBoundaries: () async => boundaries,
    );
    final route = await service.estimateBetweenDistricts('kathmandu', 'kaski');
    expect(route, isNotNull);
    expect(route!.stops, isNotEmpty);
    expect(route.stops.map((stop) => stop.id), isNot(contains('kathmandu')));
    expect(route.stops.map((stop) => stop.id), isNot(contains('kaski')));
    for (final stop in route.stops) {
      expect(stop.name, isNotEmpty);
      expect(stop.location, isNotEmpty);
      expect(stop.distanceAlongRouteKm, greaterThan(0));
      expect(stop.distanceAlongRouteKm, lessThan(route.roadDistanceKm));
    }
  });

  testWidgets('adding and removing a stop refreshes distance and travel time', (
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

    String summary() => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('route-estimate-kaski')),
            matching: find.byType(Text),
          ),
        )
        .data!;
    final before = summary();

    final addStop = find.byKey(const ValueKey('add-stop-kaski'));
    await tester.ensureVisible(addStop);
    await tester.tap(addStop);
    await tester.pumpAndSettle();
    final option = find.byKey(const ValueKey('stop-option-kaski-dhading'));
    await tester.scrollUntilVisible(
      option,
      100,
      scrollable: find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(option);
    await tester.pumpAndSettle();
    final afterAdd = summary();
    expect(afterAdd, isNot(before));
    expect(
      find.byKey(const ValueKey('remove-stop-kaski-dhading')),
      findsOneWidget,
    );

    final remove = find.byKey(const ValueKey('remove-stop-kaski-dhading'));
    await tester.ensureVisible(remove);
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(summary(), before);
  });

  testWidgets('planner shows empty stop state when only endpoints exist', (
    tester,
  ) async {
    final endpointsOnly = RouteEstimateService(
      loadBoundaries: () async => boundaries
          .where((b) => b.id == 'kathmandu' || b.id == 'kaski')
          .toList(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: YatraPlannerScreen(
          routeService: endpointsOnly,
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
    expect(find.byKey(const ValueKey('route-stops-kaski')), findsOneWidget);
    expect(
      find.text('No verified stops are available for this route.'),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('route-stop-kaski-kathmandu')),
      findsNothing,
    );
    final addStop = find.byKey(const ValueKey('add-stop-kaski'));
    expect(tester.widget<TextButton>(addStop).onPressed, isNull);
  });

  testWidgets('planner shows unavailable state when routing has no data', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: YatraPlannerScreen(
          routeService: RouteEstimateService(
            loadBoundaries: () async => const [],
          ),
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

    expect(
      find.byKey(const ValueKey('route-unavailable-kaski')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('route-estimate-kaski')), findsNothing);
    expect(find.byKey(const ValueKey('route-stops-kaski')), findsNothing);
    expect(find.textContaining('Route estimate unavailable'), findsOneWidget);
    expect(find.textContaining(' km'), findsNothing);
  });

  testWidgets('planner lists relevant stops with location and distance', (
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

    final stops = find.byKey(const ValueKey('route-stops-kaski'));
    expect(stops, findsOneWidget);
    expect(
      find.descendant(
        of: stops,
        matching: find.textContaining('km along route'),
      ),
      findsWidgets,
    );
    expect(
      find.descendant(of: stops, matching: find.byType(Text)),
      findsWidgets,
    );
  });

  testWidgets('changing transport mode refreshes the route estimate', (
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

    String estimateText() {
      final text = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('route-estimate-kaski')),
          matching: find.byType(Text),
        ),
      );
      return text.data!;
    }

    final carEstimate = estimateText();
    expect(carEstimate, contains('Car'));

    final mode = find.byKey(const ValueKey('transport-mode'));
    await tester.ensureVisible(mode);
    await tester.tap(mode);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Walking').last);
    await tester.pumpAndSettle();

    final walkingEstimate = estimateText();
    expect(walkingEstimate, contains('Walking'));
    expect(walkingEstimate, isNot(carEstimate));
  });

  testWidgets('planner shows unavailable route message without fake values', (
    tester,
  ) async {
    final unavailableService = RouteEstimateService(
      loadBoundaries: () async => throw StateError('coordinates unavailable'),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: YatraPlannerScreen(
          routeService: unavailableService,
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

    final unavailable = find.byKey(const ValueKey('route-unavailable-kaski'));
    expect(unavailable, findsOneWidget);
    expect(find.byKey(const ValueKey('route-estimate-kaski')), findsNothing);
    expect(
      find.descendant(of: unavailable, matching: find.textContaining(' km')),
      findsNothing,
    );
    expect(
      find.descendant(of: unavailable, matching: find.textContaining('min')),
      findsNothing,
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
