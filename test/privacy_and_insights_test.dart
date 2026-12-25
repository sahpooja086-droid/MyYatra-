import 'dart:async';

import 'package:flutter/material.dart';
import 'package:myyatra/screens/insights/journey_insights_screen.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:myyatra/data/data_use_inputs.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/journal_entry_model.dart';
import 'package:myyatra/models/journey_models.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/models/review_model.dart';
import 'package:myyatra/models/travel_habits_model.dart';
import 'package:myyatra/models/visit_model.dart';
import 'package:myyatra/screens/reviews/review_tile.dart';
import 'package:myyatra/screens/settings/data_use_screen.dart';
import 'package:myyatra/services/insights_service.dart';
import 'package:myyatra/services/gap_summary_service.dart';

class _InsightsStub implements TravelInsightsService {
  var response = StreamController<TravelInsights?>.broadcast();
  Object? recalculateError;
  Completer<TravelInsights>? recalculateResult;
  TravelInsights? latestSnapshot;
  int recalculateCalls = 0;

  @override
  Future<TravelInsights> build({bool saveDna = false}) =>
      Future.error(StateError('Use the stored insights stream in this test.'));

  @override
  Stream<TravelInsights?> watchSaved() => response.stream;

  void emit(TravelInsights? insights) {
    latestSnapshot = insights;
    response.add(insights);
  }

  @override
  Future<TravelInsights> recalculate() async {
    recalculateCalls++;
    if (recalculateError != null) throw recalculateError!;
    if (recalculateResult != null) return recalculateResult!.future;
    await Future<void>.delayed(Duration.zero);
    if (latestSnapshot != null) return latestSnapshot!;
    return TravelInsightsService.compute(
      visits: [],
      journal: [],
      photos: [],
      districts: [],
      places: [],
    );
  }

  @override
  Future<GapSummary> explainGaps(GapAnalysisModel gaps) =>
      const GapSummaryService().explain(gaps);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

TravelInsights _gapSnapshot({required int coverage}) => TravelInsights(
  dna: const JourneyDnaModel(traits: [], summary: ''),
  gapAnalysis: GapAnalysisModel(
    visitedDistricts: coverage == 100 ? 1 : 0,
    targetDistricts: 1,
    unvisitedDistricts: coverage == 100 ? const [] : const ['Old district'],
    missingExperienceTypes: const [],
    coveragePercent: coverage,
    experienceVisitCounts: const {
      'Nature': 3,
      'Adventure': 0,
      'Culture': 0,
      'Food': 0,
      'Historical': 0,
      'Religious/Spiritual': 0,
    },
    recordedVisits: 3,
  ),
  recommendations: const [],
);

void main() {
  testWidgets(
    'Gaps uses injected owner data and renders loading and empty states',
    (tester) async {
      final service = _InsightsStub();
      addTearDown(service.response.close);
      await tester.pumpWidget(
        MaterialApp(
          home: JourneyInsightsScreen(initialIndex: 1, service: service),
        ),
      );
      await tester.pump();
      expect(service.recalculateCalls, greaterThan(0));
      service.emit(
        TravelInsightsService.compute(
          visits: [],
          journal: [],
          photos: [],
          districts: [],
          places: [],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0% district coverage'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No published districts are available yet.'),
        120,
        scrollable: find.byType(Scrollable).last,
      );
      expect(
        find.text('You have covered every published district.'),
        findsNothing,
      );
    },
  );

  testWidgets('Gaps hides saved metrics until server refresh succeeds', (
    tester,
  ) async {
    final service = _InsightsStub()
      ..recalculateResult = Completer<TravelInsights>();
    addTearDown(service.response.close);
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyInsightsScreen(initialIndex: 1, service: service),
      ),
    );
    service.emit(_gapSnapshot(coverage: 17));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('17% district coverage'), findsNothing);
    expect(find.textContaining('Old district'), findsNothing);

    service.recalculateResult!.complete(_gapSnapshot(coverage: 100));
    await tester.pumpAndSettle();
    expect(find.text('100% district coverage'), findsOneWidget);
    expect(find.text('17% district coverage'), findsNothing);
    expect(find.textContaining('Old district'), findsNothing);
  });

  testWidgets('Gaps hides saved metrics and offers retry on refresh failure', (
    tester,
  ) async {
    final service = _InsightsStub()
      ..recalculateError = StateError('server read failed');
    addTearDown(service.response.close);
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyInsightsScreen(initialIndex: 1, service: service),
      ),
    );
    service.emit(_gapSnapshot(coverage: 17));
    await tester.pumpAndSettle();

    expect(find.textContaining('server read failed'), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
    expect(find.text('17% district coverage'), findsNothing);
    expect(find.textContaining('Old district'), findsNothing);
  });
  testWidgets(
    'Gaps displays load errors and retries with the same injected service',
    (tester) async {
      final service = _InsightsStub();
      addTearDown(() async => service.response.close());
      await tester.pumpWidget(
        MaterialApp(
          home: JourneyInsightsScreen(initialIndex: 1, service: service),
        ),
      );
      await tester.pump();
      service.response.addError(StateError('offline'));
      await tester.pumpAndSettle();
      expect(find.textContaining('offline'), findsOneWidget);
      service.response.close();
      service.response = StreamController<TravelInsights?>.broadcast();
      await tester.tap(find.byTooltip('Refresh insights'));
      await tester.pump();
      service.emit(
        TravelInsightsService.compute(
          visits: [],
          journal: [],
          photos: [],
          districts: [],
          places: [],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0% district coverage'), findsOneWidget);
      expect(find.textContaining('offline'), findsNothing);
    },
  );

  testWidgets('Gaps recovers from an absent saved snapshot', (tester) async {
    final service = _InsightsStub();
    addTearDown(service.response.close);
    service.recalculateError = StateError('catalog permission denied');
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyInsightsScreen(initialIndex: 1, service: service),
      ),
    );
    service.emit(null);
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('catalog permission denied'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    service.recalculateError = null;
    await tester.tap(find.byTooltip('Refresh insights'));
    await tester.pumpAndSettle();
    expect(find.text('0% district coverage'), findsOneWidget);
  });

  testWidgets('Gaps asks users with no visits to add visited districts', (
    tester,
  ) async {
    final service = _InsightsStub();
    addTearDown(service.response.close);
    var openedVisits = false;
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyInsightsScreen(
          initialIndex: 1,
          service: service,
          onAddVisitedDistricts: () => openedVisits = true,
        ),
      ),
    );
    service.emit(
      TravelInsightsService.compute(
        visits: [],
        journal: [],
        photos: [],
        districts: [],
        places: [],
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Add visited districts first'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Add visited districts first'), findsOneWidget);
    expect(find.text('Explored vs unexplored experiences'), findsNothing);
    await tester.drag(find.byType(ListView).last, const Offset(0, -120));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add visited districts'));
    expect(openedVisits, isTrue);
  });

  testWidgets('Gaps chart displays actual counts and low-visit categories', (
    tester,
  ) async {
    final service = _InsightsStub();
    addTearDown(service.response.close);
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyInsightsScreen(initialIndex: 1, service: service),
      ),
    );
    service.emit(
      TravelInsightsService.compute(
        visits: [
          VisitModel(id: 'n1', districtId: 'kaski', activityTypes: ['Nature']),
          VisitModel(id: 'n2', districtId: 'kaski', activityTypes: ['Nature']),
          VisitModel(id: 'f1', districtId: 'kaski', activityTypes: ['Food']),
        ],
        journal: [],
        photos: [],
        districts: [],
        places: [],
        lowExperienceVisitThreshold: 1,
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Explored vs unexplored experiences'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    final nature = find.byKey(const ValueKey('gap-experience-Nature'));
    final food = find.byKey(const ValueKey('gap-experience-Food'));
    final adventure = find.byKey(const ValueKey('gap-experience-Adventure'));
    expect(
      find.descendant(of: nature, matching: find.text('Nature')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: nature, matching: find.text('2 visits')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: food, matching: find.text('Food')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: food, matching: find.text('1 visit')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: adventure, matching: find.text('Adventure')),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(
      find.text('Your Experience Gaps'),
      120,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      find.text('You have not recorded a visit in this experience type yet.'),
      findsWidgets,
    );
    expect(
      find.text(
        'Only 1 recorded visit so far; try another to broaden your experience.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'DNA chart shows all stored categories and fits a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final service = _InsightsStub();
      addTearDown(service.response.close);
      await tester.pumpWidget(
        MaterialApp(home: JourneyInsightsScreen(service: service)),
      );
      service.emit(
        TravelInsights(
          dna: const JourneyDnaModel(traits: [], summary: ''),
          gapAnalysis: const GapAnalysisModel(
            visitedDistricts: 0,
            targetDistricts: 0,
            unvisitedDistricts: [],
            missingExperienceTypes: [],
            coveragePercent: 0,
          ),
          recommendations: const [],
          dnaScores: const {
            'Nature': 3,
            'Adventure': 2,
            'Culture': 1,
            'Food': 0,
            'Historical': 4,
            'Religious/Spiritual': 5,
          },
        ),
      );
      await tester.pumpAndSettle();
      for (final label in [
        'Nature',
        'Adventure',
        'Culture',
        'Food',
        'Historical',
        'Religious / Spiritual',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      for (final display in [
        '3 points',
        '2 points',
        '1 point',
        '0 points',
        '4 points',
        '5 points',
      ]) {
        expect(find.text(display), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    },
  );

  group('Story 1: private records are scoped to the owner', () {
    test(
      'insight inputs are assembled only from the owner-provided records',
      () {
        // The service has no API surface that accepts another user's ID; these
        // models represent data already fetched from users/{uid}.
        final insights = TravelInsightsService.compute(
          visits: [
            _visit(placeName: 'Sarangkot', districtId: 'kaski', rating: 5),
          ],
          journal: [
            JournalEntryModel(
              id: 'entry',
              title: 'Sunrise hike',
              body: 'A quiet mountain morning.',
              placeId: 'kaski--sarangkot',
              districtId: 'kaski',
              entryDate: DateTime(2026, 1, 2),
            ),
          ],
          photos: const [],
          districts: [
            _district(
              id: 'kaski',
              name: 'Kaski',
              experienceTypes: const ['Nature', 'Adventure'],
            ),
            _district(
              id: 'chitwan',
              name: 'Chitwan',
              experienceTypes: const ['Nature', 'Culture'],
            ),
          ],
          places: const [],
        );

        expect(insights.dna.traits, contains('Nature'));
        expect(insights.gapAnalysis.visitedDistricts, 1);
        expect(insights.gapAnalysis.targetDistricts, 2);
        expect(insights.gapAnalysis.coveragePercent, 50);
        expect(insights.gapAnalysis.unvisitedDistricts, ['Chitwan']);
      },
    );
  });

  group('Story 2: saved insights survive a Firestore round trip', () {
    test('refreshNow waits for the insights refresh to finish', () async {
      final sync = TravelProfileSync.instance;
      final oldOverride = sync.recalculateOverride;
      final refresh = Completer<void>();
      sync.recalculateOverride = () => refresh.future;
      addTearDown(() => sync.recalculateOverride = oldOverride);

      var completed = false;
      final operation = sync.refreshNow().then((_) => completed = true);
      await Future<void>.delayed(Duration.zero);
      expect(completed, isFalse);
      refresh.complete();
      await operation;
      expect(completed, isTrue);
    });

    test('empty refreshes cannot replace previously saved positive scores', () {
      expect(
        TravelInsights.shouldReplaceScores(
          const {'Food': 3},
          const {'Food': 0},
        ),
        isFalse,
      );
      expect(
        TravelInsights.shouldReplaceScores(
          const {'Food': 3},
          const {'Food': 3, 'Nature': 1},
        ),
        isTrue,
      );
    });

    test(
      'the existing six-category scores are the map persisted to Firestore',
      () {
        const preferences = TravelHabitsModel(
          travelFrequency: 'Frequently',
          travelStyle: 'Nature',
          usualCompanions: 'Friends',
          interests: [
            'Nature',
            'Adventure',
            'Culture',
            'Food',
            'Historical',
            'Religious / Spiritual',
          ],
        );
        final calculated = TravelInsightsService.compute(
          visits: const [],
          journal: const [],
          photos: const [],
          districts: const [],
          places: const [],
          preferences: preferences,
        );
        expect(calculated.dnaScores, {
          'Nature': 5,
          'Adventure': 3,
          'Culture': 3,
          'Historical': 3,
          'Food': 3,
          'Religious/Spiritual': 3,
        });
        expect(calculated.toFirestore()['dnaScores'], calculated.dnaScores);
      },
    );

    test('counts actual unique visits per experience category', () {
      const places = [
        PlaceModel(
          id: 'nature-place',
          name: 'Nature',
          category: 'Nature',
          districtId: 'kaski',
          description: '',
        ),
        PlaceModel(
          id: 'food-place',
          name: 'Food',
          category: 'Food',
          districtId: 'kaski',
          description: '',
        ),
        PlaceModel(
          id: 'history-place',
          name: 'History',
          category: 'Historical',
          districtId: 'kaski',
          description: '',
        ),
      ];
      VisitModel visit(
        String id,
        String placeId, {
        List<String> activities = const [],
      }) => VisitModel(
        id: id,
        districtId: 'kaski',
        placeId: placeId,
        activityTypes: activities,
      );

      final insights = TravelInsightsService.compute(
        visits: [
          visit('nature-1', 'nature-place', activities: const ['Adventure']),
          visit('nature-1', 'nature-place'),
          visit('nature-2', 'nature-place'),
          visit('food-1', 'food-place', activities: const ['Culture']),
          visit('history-1', 'history-place'),
        ],
        journal: [],
        photos: [],
        districts: [],
        places: places,
      );

      expect(insights.gapAnalysis.recordedVisits, 4);
      expect(insights.gapAnalysis.experienceVisitCounts, {
        'Nature': 2,
        'Adventure': 1,
        'Culture': 1,
        'Food': 1,
        'Historical': 1,
        'Religious/Spiritual': 0,
      });
      expect(insights.gapAnalysis.lowVisitThreshold, 2);
      expect(insights.toFirestore()['gapExperienceCounts'], {
        'Nature': 2,
        'Adventure': 1,
        'Culture': 1,
        'Food': 1,
        'Historical': 1,
        'Religious/Spiritual': 0,
      });
    });

    test(
      'zero visits produce six real zero counts and threshold is configurable',
      () {
        final insights = TravelInsightsService.compute(
          visits: [],
          journal: [],
          photos: [],
          districts: [],
          places: [],
          lowExperienceVisitThreshold: 1,
        );
        expect(insights.gapAnalysis.recordedVisits, 0);
        expect(
          insights.gapAnalysis.experienceVisitCounts!.values,
          everyElement(0),
        );
        expect(insights.gapAnalysis.lowVisitThreshold, 1);
      },
    );

    test('maps each stored DNA category score without changing its value', () {
      const scores = {
        'Nature': 3,
        'Adventure': 2,
        'Culture': 1,
        'Food': 0,
        'Historical': 4,
        'Religious/Spiritual': 5,
      };
      final loaded = TravelInsights.fromMap({'dnaScores': scores});
      expect(loaded.dnaScores, scores);
    });

    test('leaves missing score fields absent instead of inventing values', () {
      final loaded = TravelInsights.fromMap({
        'dnaScores': {'Nature': 7},
      });
      expect(loaded.dnaScores, {'Nature': 7});
      expect(loaded.dnaScores.containsKey('Food'), isFalse);
    });

    test('maps legacy History and Spiritual keys to chart categories', () {
      final loaded = TravelInsights.fromMap({
        'dnaScores': {'History': 4, 'Spiritual': 2},
      });
      expect(loaded.dnaScores, {'Historical': 4, 'Religious/Spiritual': 2});
    });

    test(
      'the DNA, gap, scores, recommendations and timestamp reload intact',
      () {
        final saved = TravelInsights(
          dna: const JourneyDnaModel(
            traits: ['Nature', 'Culture'],
            summary: 'A nature-first explorer.',
          ),
          gapAnalysis: const GapAnalysisModel(
            visitedDistricts: 2,
            targetDistricts: 4,
            unvisitedDistricts: ['Chitwan', 'Baglung'],
            missingExperienceTypes: ['Food'],
            coveragePercent: 50,
            experienceVisitCounts: {'Nature': 2, 'Food': 1},
            recordedVisits: 3,
            lowVisitThreshold: 1,
          ),
          recommendations: const [
            RecommendationModel(
              title: 'Taste Chitwan',
              reason: 'Food is still missing from your DNA.',
              districtId: 'chitwan',
              experienceType: 'Food',
            ),
          ],
          dnaScores: const {'Nature': 5, 'Culture': 3},
        );
        final data = saved.toFirestore()
          ..['updatedAt'] = DateTime(2026, 12, 14, 19, 30);

        final loaded = TravelInsights.fromMap(data);

        expect(loaded.dna.traits, ['Nature', 'Culture']);
        expect(loaded.dna.summary, 'A nature-first explorer.');
        expect(loaded.dnaScores, {'Nature': 5, 'Culture': 3});
        expect(loaded.gapAnalysis.visitedDistricts, 2);
        expect(loaded.gapAnalysis.unvisitedDistricts, ['Chitwan', 'Baglung']);
        expect(loaded.gapAnalysis.missingExperienceTypes, ['Food']);
        expect(loaded.gapAnalysis.experienceVisitCounts, {
          'Nature': 2,
          'Food': 1,
        });
        expect(loaded.gapAnalysis.recordedVisits, 3);
        expect(loaded.gapAnalysis.lowVisitThreshold, 1);
        expect(loaded.recommendations.single.districtId, 'chitwan');
        expect(loaded.updatedAt, DateTime(2026, 12, 14, 19, 30));
      },
    );

    test('stated preferences add interest and travel-style DNA scores', () {
      final insights = TravelInsightsService.compute(
        visits: [
          _visit(placeName: 'Sarangkot', districtId: 'kaski', rating: 5),
        ],
        journal: const [],
        photos: const [],
        districts: [
          _district(
            id: 'kaski',
            name: 'Kaski',
            experienceTypes: const ['Nature', 'Adventure', 'Culture', 'Food'],
          ),
        ],
        places: const [],
        preferences: const TravelHabitsModel(
          travelFrequency: 'A few times a year',
          travelStyle: 'Adventure',
          usualCompanions: 'Friends',
          interests: ['Culture', 'Food'],
        ),
      );

      expect(insights.dnaScores['Culture'], greaterThanOrEqualTo(3));
      expect(insights.dnaScores['Food'], greaterThanOrEqualTo(3));
      expect(insights.dnaScores['Adventure'], greaterThanOrEqualTo(2));
      expect(insights.toFirestore()['dnaScores'], insights.dnaScores);
      expect(insights.dnaScores.keys.toSet(), {
        'Nature',
        'Adventure',
        'Culture',
        'Historical',
        'Food',
        'Religious/Spiritual',
      });
      expect(insights.dnaScores['Food'], 3);
    });
  });

  group('Story 3: reviews expose only the display name', () {
    testWidgets('a review tile never renders the owner UID or email', (
      tester,
    ) async {
      const review = ReviewModel(
        id: 'review',
        ownerUid: 'private-owner-uid',
        displayName: 'Pooja Traveler',
        targetType: ReviewModel.placeTarget,
        targetId: 'kaski--sarangkot',
        rating: 5,
        text: 'Beautiful sunrise viewpoint.',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: ReviewTile(review: review)),
        ),
      );

      expect(find.text('Pooja Traveler'), findsOneWidget);
      expect(find.textContaining('private-owner-uid'), findsNothing);
      expect(find.textContaining('@'), findsNothing);
      expect(find.text('Beautiful sunrise viewpoint.'), findsOneWidget);
    });

    test('review document IDs are deterministic and owner-scoped', () {
      final first = ReviewModel.documentIdFor(
        ownerUid: 'traveler-uid',
        targetType: ReviewModel.placeTarget,
        targetId: 'kaski--sarangkot',
      );
      final second = ReviewModel.documentIdFor(
        ownerUid: 'traveler-uid',
        targetType: ReviewModel.placeTarget,
        targetId: 'kaski--sarangkot',
      );
      expect(first, second);
      expect(first, startsWith('traveler-uid--place--'));
    });
  });

  group('Story 2: data-use page lists every input and purpose', () {
    testWidgets('the page names the inputs behind each insight', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: DataUseScreen()));

      expect(find.text('How your data is used'), findsOneWidget);

      final scrollable = find.byType(Scrollable).first;
      for (final label in [
        'Visits',
        'Journal entries',
        'Photos',
        'District experience types',
        'Your reviews',
        'Preferences',
      ]) {
        await tester.scrollUntilVisible(
          find.text(label),
          120,
          scrollable: scrollable,
        );
        expect(find.text(label), findsOneWidget);
      }

      await tester.scrollUntilVisible(
        find.text('Derived results'),
        300,
        scrollable: scrollable,
      );
      expect(find.textContaining('Journey DNA'), findsWidgets);
      expect(find.textContaining('Gap analysis'), findsWidgets);
      expect(find.textContaining('Recommendations'), findsWidgets);
    });

    test('every purpose is covered by at least one declared input', () {
      for (final purpose in DataUsePurpose.values) {
        expect(
          dataUseInputs.any((input) => input.purposes.contains(purpose)),
          isTrue,
          reason: 'No input is declared for $purpose',
        );
      }
    });
  });
}

VisitModel _visit({
  required String placeName,
  required String districtId,
  required int rating,
}) {
  return VisitModel(
    id: 'visit',
    placeId: '$districtId--${placeName.toLowerCase()}',
    placeName: placeName,
    districtId: districtId,
    visitedAt: DateTime(2026, 1, 1),
    notes: 'A mountain sunrise hike.',
    rating: rating,
  );
}

DistrictModel _district({
  required String id,
  required String name,
  required List<String> experienceTypes,
}) {
  return DistrictModel(
    id: id,
    name: name,
    province: 'Gandaki',
    description: '$name travel information',
    experienceTypes: experienceTypes,
  );
}
