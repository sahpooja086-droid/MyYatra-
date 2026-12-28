import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/district_visit_model.dart';
import 'package:myyatra/models/journey_models.dart';
import 'package:myyatra/screens/visits/district_challenges_screen.dart';
import 'package:myyatra/services/district_challenge_service.dart';
import 'package:myyatra/services/district_visits_service.dart';

DistrictModel _district(String id, String name, List<String> types) =>
    DistrictModel(
      id: id,
      name: name,
      province: '',
      description: '',
      experienceTypes: types,
    );

GapAnalysisModel _gaps({
  List<String> missing = const [],
  Map<String, int>? counts,
  List<String> unvisited = const [],
  int threshold = 2,
}) => GapAnalysisModel(
  visitedDistricts: 1,
  targetDistricts: 4,
  unvisitedDistricts: unvisited,
  missingExperienceTypes: missing,
  coveragePercent: 25,
  experienceVisitCounts: counts,
  recordedVisits: 3,
  lowVisitThreshold: threshold,
);

DistrictVisitModel _visit(String districtId) => DistrictVisitModel(
  districtId: districtId,
  name: districtId,
  visitedAt: DateTime(2026, 1, 1),
);

class _FakeVisitsService implements DistrictVisitsService {
  _FakeVisitsService(this.visits);

  final Map<String, DistrictVisitModel> visits;

  @override
  Future<Map<String, DistrictVisitModel>> getVisits() async => visits;

  @override
  Future<void> removeVisit(String districtId) async {}

  @override
  Future<void> saveVisit(DistrictVisitModel visit) async {}

  @override
  Stream<Map<String, DistrictVisitModel>> watchVisits() => Stream.value(visits);
}

class _StreamVisitsService implements DistrictVisitsService {
  final controller = StreamController<Map<String, DistrictVisitModel>>.broadcast();
  Map<String, DistrictVisitModel> visits = {};

  @override
  Future<Map<String, DistrictVisitModel>> getVisits() async => visits;

  @override
  Future<void> removeVisit(String districtId) async {}

  @override
  Future<void> saveVisit(DistrictVisitModel visit) async {}

  @override
  Stream<Map<String, DistrictVisitModel>> watchVisits() => controller.stream;

  void markVisited(String districtId) {
    visits = {...visits, districtId: _visit(districtId)};
    controller.add(visits);
  }

  Future<void> dispose() => controller.close();
}

void main() {
  final districts = [
    _district('kaski', 'Kaski', ['Nature', 'Adventure']),
    _district('chitwan', 'Chitwan', ['Nature']),
    _district('kathmandu', 'Kathmandu', ['Culture', 'Historical']),
  ];

  test('missing experience gap generates a nature district challenge', () {
    final challenges = DistrictChallengeGenerator.generate(
      gaps: _gaps(
        missing: ['Nature'],
        counts: {'Nature': 0, 'Culture': 4},
      ),
      districts: districts,
    );

    expect(challenges, hasLength(1));
    final challenge = challenges.single;
    expect(challenge.experienceType, 'Nature');
    expect(challenge.description, contains('Nature'));
    expect(challenge.target, 1);
    expect(challenge.districtIds, containsAll(['kaski', 'chitwan']));
    expect(challenge.progress([_visit('kaski')]), 1);
    expect(challenge.progress([_visit('kathmandu')]), 0);
  });

  test('low-visit category gap targets the least explored category', () {
    final challenges = DistrictChallengeGenerator.generate(
      gaps: _gaps(
        counts: {'Nature': 1, 'Culture': 4, 'Historical': 0},
        threshold: 2,
      ),
      districts: districts,
    );

    expect(challenges, isNotEmpty);
    expect(challenges.first.experienceType, 'Historical');
    expect(challenges.first.districtIds, {'kathmandu'});
  });

  test('generated challenge prefers unvisited districts that match the gap', () {
    final challenges = DistrictChallengeGenerator.generate(
      gaps: _gaps(missing: ['Nature']),
      districts: districts,
      visitedDistrictIds: const ['kaski'],
    );

    expect(challenges.single.districtIds, {'chitwan'});
  });

  test('gap category with no matching published district is skipped', () {
    final challenges = DistrictChallengeGenerator.generate(
      gaps: _gaps(missing: ['Food']),
      districts: districts,
    );

    expect(challenges, isEmpty);
  });

  test('unvisited district gap generates a district challenge', () {
    final challenges = DistrictChallengeGenerator.generate(
      gaps: _gaps(unvisited: const ['Kaski', 'Chitwan']),
      districts: districts,
    );

    expect(challenges, hasLength(1));
    expect(challenges.single.id, 'gap-unvisited-district');
    expect(challenges.single.description, contains('Kaski'));
    expect(challenges.single.districtIds, containsAll(['kaski', 'chitwan']));
    expect(challenges.single.progress([_visit('kaski')]), 1);
  });

  test('no gaps generates no challenges', () {
    final challenges = DistrictChallengeGenerator.generate(
      gaps: _gaps(counts: {'Nature': 3, 'Culture': 4}),
      districts: districts,
    );

    expect(challenges, isEmpty);
  });

  testWidgets('challenges screen shows generated gap challenges first', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictChallengesScreen(
          visitsService: _FakeVisitsService({
            'kaski': _visit('kaski'),
          }),
          loadGeneratedChallenges: () async => DistrictChallengeGenerator.generate(
            gaps: _gaps(missing: const ['Nature']),
            districts: districts,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nature Explorer'), findsOneWidget);
    expect(
      find.textContaining('Visit a district known for Nature'),
      findsOneWidget,
    );
    expect(find.text('1 / 1 - Completed'), findsOneWidget);
    expect(find.byKey(const ValueKey('challenge-gap-nature')), findsOneWidget);
    expect(find.text('Bagmati Explorer'), findsOneWidget);
  });

  testWidgets('I can accept a generated challenge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictChallengesScreen(
          visitsService: _FakeVisitsService(const {}),
          loadGeneratedChallenges: () async => DistrictChallengeGenerator.generate(
            gaps: _gaps(missing: const ['Nature']),
            districts: districts,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final accept = find.byKey(const ValueKey('accept-challenge-gap-nature'));
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();

    expect(find.text('Accepted'), findsOneWidget);
    expect(accept, findsNothing);
    expect(find.byKey(const ValueKey('challenge-gap-nature')), findsOneWidget);
  });

  testWidgets('I can dismiss a generated challenge', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictChallengesScreen(
          visitsService: _FakeVisitsService(const {}),
          loadGeneratedChallenges: () async => DistrictChallengeGenerator.generate(
            gaps: _gaps(missing: const ['Nature']),
            districts: districts,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dismiss = find.byKey(const ValueKey('dismiss-challenge-gap-nature'));
    await tester.ensureVisible(dismiss);
    await tester.tap(dismiss);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('challenge-gap-nature')), findsNothing);
    expect(find.text('Nature Explorer'), findsNothing);
    expect(find.text('Bagmati Explorer'), findsOneWidget);
  });

  testWidgets('accepted challenge completes when a matching district is visited', (
    tester,
  ) async {
    final visitsService = _StreamVisitsService();
    addTearDown(visitsService.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictChallengesScreen(
          visitsService: visitsService,
          loadGeneratedChallenges: () async => DistrictChallengeGenerator.generate(
            gaps: _gaps(missing: const ['Nature']),
            districts: districts,
          ),
        ),
      ),
    );
    visitsService.controller.add(const {});
    await tester.pumpAndSettle();

    final accept = find.byKey(const ValueKey('accept-challenge-gap-nature'));
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('Completed'), findsNothing);

    visitsService.markVisited('kathmandu');
    await tester.pumpAndSettle();
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('Completed'), findsNothing);

    visitsService.markVisited('kaski');
    await tester.pumpAndSettle();
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Accepted'), findsNothing);
    expect(find.text('1 / 1 - Completed'), findsOneWidget);
  });
}
