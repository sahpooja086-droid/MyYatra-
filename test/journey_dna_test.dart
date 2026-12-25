import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/journey_dna.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/models/visit_model.dart';
import 'package:myyatra/screens/dashboard/dashboard_screen.dart';
import 'package:myyatra/screens/dashboard/journey_dna_screen.dart';
import 'package:myyatra/widgets/showcase_widgets.dart';
import 'package:myyatra/services/journey_dna_service.dart';
import 'package:myyatra/services/insights_service.dart';

void main() {
  const trail = PlaceModel(
    id: 'kaski--trail',
    name: 'Trail',
    category: 'Adventure',
    districtId: 'kaski',
    description: '',
  );

  test('each of the six categories can independently lead the score', () {
    const types = {
      'Nature': 'Nature Explorer',
      'Adventure': 'Adventure Explorer',
      'Culture': 'Cultural Explorer',
      'Historical': 'History Explorer',
      'Food': 'Food Explorer',
      'Religious/Spiritual': 'Spiritual Explorer',
    };
    expect(types.keys, NepalDistrictDirectory.experienceCategories);
    for (final entry in types.entries) {
      final dna = JourneyDna.score(activityCategories: [entry.key]);
      expect(dna.scores, {
        for (final category in types.keys)
          category: category == entry.key ? 2 : 0,
      });
      expect(dna.leadingCategory, entry.key);
      expect(dna.travelerType, entry.value);
    }
  });

  for (final (lead, habits, expected) in [
    (0, {'Food'}, 'Mixed Traveler'),
    (1, {'Food'}, 'Mixed Traveler'),
    (2, <String>{}, 'Nature Explorer'),
  ]) {
    test('a $lead-point lead classifies as $expected', () {
      final result = JourneyDna.score(
        activityCategories: lead == 1 ? const [] : const ['Nature'],
        preferences: JourneyDnaPreferences(
          interests: lead == 1 ? const {'Nature'} : const {},
          habitCategories: habits,
        ),
      );
      expect(result.scores['Nature']! - result.scores['Food']!, lead);
      expect(result.leadingCategory, lead == 2 ? 'Nature' : isNull);
      expect(result.travelerType, expected);
    });
  }

  test('habits alone generate DNA; unknown preferences supply no evidence', () {
    final habits = JourneyDna.score(
      preferences: const JourneyDnaPreferences(habitCategories: {'Adventure'}),
    );
    expect(habits.basis, JourneyDnaBasis.preferencesOnly);
    expect(habits.travelerType, 'Adventure Explorer');
    expect(habits.scores['Adventure'], 2);

    final unknown = JourneyDna.score(
      visits: const [],
      preferences: const JourneyDnaPreferences(
        interests: {'Unknown'},
        habitCategories: {'Unknown'},
      ),
    );
    expect(unknown.basis, JourneyDnaBasis.insufficientData);
    expect(unknown.scores.values, everyElement(0));
    expect(unknown.travelerType, isNull);
  });

  test('storage maps History and keeps Spiritual in the live result', () {
    final dna = JourneyDna.score(
      activityCategories: const [
        'Religious/Spiritual',
        'Religious/Spiritual',
        'Historical',
      ],
    );
    final summary = JourneyDnaSummary.fromResult(dna);
    expect(dna.scores['Religious/Spiritual'], 4);
    expect(dna.scores.keys, NepalDistrictDirectory.experienceCategories);
    expect(summary.travelerType, 'Spiritual Explorer');
    expect(summary.traits, ['History']);
  });

  testWidgets('Home shows saved then live DNA and saves unique results', (
    tester,
  ) async {
    final store = _DnaStore();
    final history = StreamController<List<VisitModel>>();
    addTearDown(history.close);
    addTearDown(store.owner.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchJourneyVisits: () => history.stream,
          watchJourneyPlaces: () => Stream.value(const [trail]),
          journeyDnaStore: store,
        ),
      ),
    );
    store.saved.complete('Nature Explorer');
    await tester.pumpAndSettle();
    expect(find.text('Nature Explorer'), findsOneWidget);
    final visit = VisitModel.forPlace(
      id: 'visit-1',
      place: trail,
      visitedAt: DateTime.utc(2026),
      rating: 3,
    );
    history.add([visit]);
    await tester.pumpAndSettle();
    expect(find.text('Nature Explorer'), findsNothing);
    expect(find.text('Adventure Explorer'), findsOneWidget);
    history.add([visit]);
    await tester.pumpAndSettle();
    expect(store.saves.map((summary) => summary.traits), [
      ['Adventure'],
    ]);
    history.add([]);
    await tester.pumpAndSettle();
    expect(find.text('Adventure Explorer'), findsNothing);
    expect(find.text('Nature Explorer'), findsNothing);
    expect(store.saves, hasLength(1));
  });

  testWidgets('valid live DNA changes request persisted insights refresh', (
    tester,
  ) async {
    final history = StreamController<List<VisitModel>>();
    final catalog = StreamController<List<PlaceModel>>();
    addTearDown(history.close);
    addTearDown(catalog.close);
    final sync = TravelProfileSync.instance;
    final oldOverride = sync.recalculateOverride;
    var refreshes = 0;
    sync.recalculateOverride = () async {
      refreshes++;
    };
    addTearDown(() => sync.recalculateOverride = oldOverride);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchJourneyVisits: () => history.stream,
          watchJourneyPlaces: () => catalog.stream,
          firebaseAuth: _TestFirebaseAuth(),
          firestore: _TestFirestore(),
          journeyDnaPreferences: const JourneyDnaPreferences(
            interests: {'Food'},
          ),
        ),
      ),
    );
    catalog.add(const []);
    history.add([]);
    await tester.pumpAndSettle();
    expect(refreshes, 1);

    const foodPlace = PlaceModel(
      id: 'kaski--food',
      name: 'Local food',
      category: 'Food',
      districtId: 'kaski',
      description: '',
    );
    catalog.add(const [foodPlace]);
    history.add([
      VisitModel(
        id: 'food-visit',
        placeId: foodPlace.id,
        placeName: foodPlace.name,
        districtId: 'kaski',
        visitedAt: DateTime.utc(2026),
        notes: '',
        rating: 5,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(refreshes, 2);

    history.addError(StateError('temporary travel data error'));
    await tester.pumpAndSettle();
    expect(refreshes, 2);
  });

  testWidgets(
    'late saved summaries and results from old accounts stay hidden',
    (tester) async {
      final store = _DnaStore();
      final history = StreamController<List<VisitModel>>();
      addTearDown(history.close);
      addTearDown(store.owner.close);
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            onSignOut: () {},
            watchJourneyVisits: () => history.stream,
            journeyDnaPreferences: const JourneyDnaPreferences(
              interests: {'Food'},
            ),
            journeyDnaStore: store,
          ),
        ),
      );
      history.add([]);
      await tester.pumpAndSettle();
      store.saved.complete('Nature Explorer');
      await tester.pumpAndSettle();
      expect(find.text('Food Explorer'), findsOneWidget);
      expect(find.text('Nature Explorer'), findsNothing);
      store.isCurrentOwner = false;
      store.owner.add(false);
      history.add([]);
      await tester.pumpAndSettle();
      expect(find.text('Food Explorer'), findsNothing);
      expect(store.saves, hasLength(1));
    },
  );

  test('only matching dated Place visits contribute activity evidence', () {
    final date = DateTime.utc(2026, 12, 7);
    final visit = VisitModel.forPlace(
      id: 'visit-1',
      place: trail,
      visitedAt: date,
      rating: 3,
    );
    final result = JourneyDna.score(
      visits: [
        visit,
        visit,
        const VisitModel(
          id: 'legacy',
          districtId: 'kaski',
          placeId: 'kaski--trail',
        ),
        VisitModel(
          id: 'wrong-district',
          districtId: 'ilam',
          placeId: trail.id,
          visitedAt: date,
        ),
        VisitModel(
          id: 'removed',
          districtId: 'kaski',
          placeId: 'kaski--old',
          visitedAt: date,
        ),
      ],
      places: const [trail],
    );
    expect(result.scores['Adventure'], 2);
    expect(result.travelerType, 'Adventure Explorer');
    expect(visit.placeName, 'Trail');
  });

  test(
    'distinct dated visits to one Place count without its district entry',
    () {
      final first = VisitModel.forPlace(
        id: 'first',
        place: trail,
        visitedAt: DateTime.utc(2026, 12, 7),
        rating: 3,
      );
      final second = VisitModel.forPlace(
        id: 'second',
        place: trail,
        visitedAt: DateTime.utc(2026, 12, 8),
        rating: 4,
      );
      final result = JourneyDna.score(
        visits: [
          first,
          first,
          second,
          VisitModel(
            id: 'unknown-district',
            districtId: 'unknown',
            placeId: trail.id,
            visitedAt: first.visitedAt,
          ),
          const VisitModel(id: 'empty-district', districtId: ''),
        ],
        places: const [trail],
      );
      expect(result.scores['Adventure'], 4);
      expect(result.basis, JourneyDnaBasis.travelHistory);
      expect(result.travelerType, 'Adventure Explorer');

      final unavailable = JourneyDna.score(
        visits: [first],
        preferences: const JourneyDnaPreferences(habitCategories: {'Food'}),
      );
      expect(unavailable.scores['Adventure'], 0);
      expect(unavailable.basis, JourneyDnaBasis.preferencesOnly);
      expect(unavailable.travelerType, 'Food Explorer');
    },
  );

  testWidgets('Home and detail track catalog changes and removed visits', (
    tester,
  ) async {
    final history = StreamController<List<VisitModel>>();
    final catalog = StreamController<List<PlaceModel>>();
    addTearDown(history.close);
    addTearDown(catalog.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchJourneyVisits: () => history.stream,
          watchJourneyPlaces: () => catalog.stream,
          watchStoredDnaScores: () => Stream.value(null),
          journeyDnaPreferences: const JourneyDnaPreferences(
            habitCategories: {'Nature'},
          ),
        ),
      ),
    );
    final visit = VisitModel.forPlace(
      id: 'visit',
      place: trail,
      visitedAt: DateTime.utc(2026),
      rating: 3,
    );
    history.add([visit]);
    catalog.add(const [trail]);
    await tester.pumpAndSettle();
    expect(find.text('Mixed Traveler'), findsOneWidget);
    final tile = find.byKey(const Key('dashboard-travel-style'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('Mixed Traveler'), findsOneWidget);

    catalog.add(const [
      PlaceModel(
        id: 'kaski--trail',
        name: 'Trail',
        districtId: 'kaski',
        category: 'Nature',
        description: '',
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Nature Explorer'), findsOneWidget);
    expect(find.text('4 pts'), findsOneWidget);
    history.add([]);
    await tester.pumpAndSettle();
    expect(find.text('Nature Explorer'), findsOneWidget);
    expect(find.text('Based on your preferences only.'), findsOneWidget);
    expect(find.text('4 pts'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Nature Explorer'), findsOneWidget);
  });

  testWidgets('sign-out discards a pending saved summary and later visits', (
    tester,
  ) async {
    final store = _DnaStore();
    final history = StreamController<List<VisitModel>>();
    addTearDown(store.owner.close);
    addTearDown(history.close);
    final service = JourneyDnaService(
      watchVisits: () => history.stream,
      store: store,
    );
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(home: JourneyDnaScreen(service: service)),
    );
    expect(find.text('Preparing your Journey DNA'), findsOneWidget);

    store.isCurrentOwner = false;
    store.owner.add(false);
    store.saved.complete('Nature Explorer');
    history.add([]);
    await tester.pump();
    expect(find.text('Nature Explorer'), findsNothing);
    expect(service.result, isNull);
    expect(store.writeAttempts, 0);
  });

  testWidgets('saved Firebase score stream renders all six responsive values', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final scores = StreamController<Map<String, int>?>.broadcast();
    final service = JourneyDnaService();
    addTearDown(scores.close);
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          service: service,
          watchStoredScores: () => scores.stream,
        ),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    scores.add(null);
    await tester.pumpAndSettle();
    expect(find.text('No stored category scores yet.'), findsOneWidget);

    scores.add({
      'Nature': 6,
      'Adventure': 6,
      'Culture': 3,
      'Food': 0,
      'Historical': 2,
      'Religious/Spiritual': 1,
    });
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('stored-dna-scores-card')),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Tied leading categories: Nature, Adventure'),
      findsOneWidget,
    );
    for (final (key, label, points) in [
      ('Nature', 'Nature', '6 points'),
      ('Adventure', 'Adventure', '6 points'),
      ('Culture', 'Culture', '3 points'),
      ('Food', 'Food', '0 points'),
      ('Historical', 'Historical', '2 points'),
      ('Religious/Spiritual', 'Religious / Spiritual', '1 point'),
    ]) {
      final row = find.byKey(ValueKey('stored-dna-score-$key'));
      expect(
        find.descendant(of: row, matching: find.text(label)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text(points)),
        findsOneWidget,
      );
    }
    expect(tester.takeException(), isNull);

    scores.add({'Nature': 4});
    await tester.pumpAndSettle();
    final missingFood = find.byKey(const ValueKey('stored-dna-score-Food'));
    expect(
      find.descendant(of: missingFood, matching: find.text('Not scored')),
      findsOneWidget,
    );
  });

  testWidgets('saved DNA score stream reports Firestore errors', (
    tester,
  ) async {
    final scores = StreamController<Map<String, int>?>.broadcast();
    final service = JourneyDnaService();
    addTearDown(scores.close);
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          service: service,
          watchStoredScores: () => scores.stream,
        ),
      ),
    );
    await tester.pump();
    scores.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Stored category scores could not load.'),
      findsOneWidget,
    );
    expect(find.textContaining('offline'), findsOneWidget);
  });

  for (final signOut in [false, true]) {
    testWidgets(
      'drops queued summaries when ${signOut ? 'the owner changes' : 'the result changes'}',
      (tester) async {
        final firstWrite = Completer<void>();
        final store = _DnaStore(beforeSave: (_) => firstWrite.future);
        final catalog = StreamController<List<PlaceModel>>();
        addTearDown(store.owner.close);
        addTearDown(catalog.close);
        final service = JourneyDnaService(
          store: store,
          watchVisits: () => Stream.value([
            VisitModel.forPlace(
              id: 'visit',
              place: trail,
              visitedAt: DateTime.utc(2026),
              rating: 3,
            ),
          ]),
          watchPlaces: () => catalog.stream,
        );
        addTearDown(service.dispose);
        service.start();
        catalog.add(const [trail]);
        await tester.pump();
        expect(store.writeAttempts, 1);
        for (final category in ['Nature', 'Food']) {
          catalog.add([
            PlaceModel(
              id: trail.id,
              name: trail.name,
              districtId: trail.districtId,
              category: category,
              description: '',
            ),
          ]);
          await tester.pump();
        }
        expect(service.travelerType, 'Food Explorer');
        if (signOut) {
          store.isCurrentOwner = false;
          store.owner.add(false);
          await tester.pump();
        }
        firstWrite.complete();
        await tester.pump();
        expect(store.writeAttempts, signOut ? 1 : 2);
        expect(
          store.saves.map((summary) => summary.travelerType),
          signOut ? isEmpty : ['Food Explorer'],
        );
      },
    );
  }

  testWidgets(
    'a read-only store can load a summary but is never asked to save',
    (tester) async {
      final store = _DnaStore(canWrite: false);
      final history = StreamController<List<VisitModel>>();
      addTearDown(store.owner.close);
      addTearDown(history.close);
      final service = JourneyDnaService(
        store: store,
        watchVisits: () => history.stream,
        preferences: const JourneyDnaPreferences(habitCategories: {'Food'}),
      );
      addTearDown(service.dispose);
      service.start();
      store.saved.complete('Nature Explorer');
      await tester.pump();
      expect(service.travelerType, 'Nature Explorer');
      history.add([]);
      await tester.pump();
      expect(service.travelerType, 'Food Explorer');
      expect(store.writeAttempts, 0);
    },
  );

  testWidgets(
    'pending district data and failed load never save; retry recovers',
    (tester) async {
      final districtSource = StreamController<List<DistrictModel>>();
      final store = _DnaStore();
      addTearDown(districtSource.close);
      addTearDown(store.owner.close);
      var districtAttempts = 0;
      final service = JourneyDnaService(
        store: store,
        watchVisited: () => Stream.value({'kaski'}),
        watchDistricts: () => districtAttempts++ == 0
            ? districtSource.stream
            : Stream.value([
                DistrictModel(
                  id: 'kaski',
                  name: 'Kaski',
                  province: 'Gandaki',
                  description: '',
                  experienceTypes: const ['Nature'],
                ),
              ]),
        preferences: const JourneyDnaPreferences(habitCategories: {'Nature'}),
      );
      addTearDown(service.dispose);
      await tester.pumpWidget(
        MaterialApp(home: JourneyDnaScreen(service: service)),
      );
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(store.writeAttempts, 0);
      districtSource.addError(StateError('District catalog unavailable'));
      await tester.pumpAndSettle();
      expect(find.text('Journey DNA could not load'), findsOneWidget);
      expect(store.writeAttempts, 0);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Nature Explorer'), findsOneWidget);
      expect(find.text('3 pts'), findsOneWidget);
      expect(store.saves.single.travelerType, 'Nature Explorer');
    },
  );

  testWidgets(
    'failed save keeps the live result and offers a successful retry',
    (tester) async {
      final store = _DnaStore(
        beforeSave: (attempt) async {
          if (attempt == 1) throw StateError('Temporary write failure');
        },
      );
      addTearDown(store.owner.close);
      final service = JourneyDnaService(
        store: store,
        preferences: const JourneyDnaPreferences(habitCategories: {'Nature'}),
      );
      addTearDown(service.dispose);
      await tester.pumpWidget(
        MaterialApp(home: JourneyDnaScreen(service: service)),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nature Explorer'), findsOneWidget);
      expect(find.text('Journey DNA could not be saved'), findsOneWidget);
      expect(store.saves, isEmpty);
      await tester.tap(find.text('Retry save'));
      await tester.pumpAndSettle();
      expect(find.text('Journey DNA could not be saved'), findsNothing);
      expect(find.text('Nature Explorer'), findsOneWidget);
      expect(store.writeAttempts, 2);
      expect(store.saves.single.travelerType, 'Nature Explorer');
    },
  );

  testWidgets('joins live visit records and the catalog from the dashboard', (
    tester,
  ) async {
    final history = StreamController<List<VisitModel>>();
    final storedScores = StreamController<Map<String, int>?>.broadcast();
    addTearDown(history.close);
    addTearDown(storedScores.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchJourneyVisits: () => history.stream,
          watchJourneyPlaces: () => Stream.value(const [trail]),
          watchStoredDnaScores: () => storedScores.stream,
        ),
      ),
    );
    final tile = find.byKey(const Key('dashboard-travel-style'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Preparing your Journey DNA'), findsOneWidget);
    history.add(const []);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Journey DNA unavailable'), findsOneWidget);
    history.add([
      VisitModel.forPlace(
        id: 'visit-1',
        place: trail,
        visitedAt: DateTime.utc(2026),
        rating: 3,
      ),
    ]);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Adventure Explorer'), findsOneWidget);
    expect(find.text('2 pts'), findsOneWidget);
  });

  testWidgets('a required Place catalog error can be retried', (tester) async {
    var catalogAttempts = 0;
    final visit = VisitModel.forPlace(
      id: 'visit-1',
      place: trail,
      visitedAt: DateTime.utc(2026),
      rating: 3,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          watchVisits: () => Stream.value([visit]),
          watchPlaces: () => catalogAttempts++ == 0
              ? Stream.error(StateError('Catalog unavailable'))
              : Stream.value(const [trail]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Journey DNA could not load'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Adventure Explorer'), findsOneWidget);
  });

  testWidgets('waits for empty history and does not save unknown preferences', (
    tester,
  ) async {
    final visits = StreamController<Set<String>>();
    final store = _DnaStore();
    addTearDown(visits.close);
    addTearDown(store.owner.close);
    final service = JourneyDnaService(
      watchVisited: () => visits.stream,
      store: store,
      preferences: const JourneyDnaPreferences(interests: {'Unknown'}),
    );
    addTearDown(service.dispose);
    await tester.pumpWidget(
      MaterialApp(home: JourneyDnaScreen(service: service)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Journey DNA unavailable'), findsNothing);
    expect(store.writeAttempts, 0);
    visits.add({});
    await tester.pumpAndSettle();
    store.saved.complete('Nature Explorer');
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Journey DNA unavailable'), findsOneWidget);
    expect(find.byType(ShowcaseCategoryIcon), findsNothing);
    expect(find.text('Journey DNA unavailable'), findsOneWidget);
    expect(find.text('Nature Explorer'), findsNothing);
    expect(store.writeAttempts, 0);
  });

  test('no evidence has six zero scores and no fabricated type', () {
    final result = JourneyDna.score();
    expect(result.scores.keys, NepalDistrictDirectory.experienceCategories);
    expect(result.scores.values, everyElement(0));
    expect(result.basis, JourneyDnaBasis.insufficientData);
    expect(result.travelerType, isNull);
  });

  test('preferences only can classify a traveler or return Mixed Traveler', () {
    final cultural = JourneyDna.score(
      preferences: const JourneyDnaPreferences(interests: {'Culture'}),
    );
    expect(cultural.basis, JourneyDnaBasis.preferencesOnly);
    expect(cultural.travelerType, 'Cultural Explorer');
    final mixed = JourneyDna.score(
      preferences: const JourneyDnaPreferences(
        interests: {'Culture', 'Unknown'},
        habitCategories: {'Food'},
      ),
    );
    expect(mixed.travelerType, 'Mixed Traveler');
    expect(mixed.scores['Culture'], 3);
    expect(mixed.scores['Food'], 2);
  });

  test(
    'scores unique visited district categories plus recorded activities',
    () {
      final kaski = DistrictModel(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: '',
        experienceTypes: const ['Nature', 'Nature', 'Adventure'],
      );
      final result = JourneyDna.score(
        visitedDistrictIds: const {'kaski'},
        districts: [kaski, kaski],
        activityCategories: const ['Adventure', 'Unknown'],
      );
      expect(result.basis, JourneyDnaBasis.travelHistory);
      expect(result.scores['Nature'], 1);
      expect(result.scores['Adventure'], 3);
      expect(result.travelerType, 'Adventure Explorer');
    },
  );

  testWidgets('shows the preferences-only result when there are no visits', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          watchVisited: () => Stream.value(<String>{}),
          preferences: const JourneyDnaPreferences(interests: {'Food'}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Food Explorer'), findsOneWidget);
    expect(find.text('Based on your preferences only.'), findsOneWidget);
    final food = find.byKey(const ValueKey('journey-score-Food'));
    expect(tester.widget(food), isA<Container>());
    for (final label in [
      'Nature',
      'Culture',
      'Adventure',
      'Food',
      'History',
      'Spiritual',
    ]) {
      expect(
        find.byKey(ValueKey('journey-score-$label')),
        findsOneWidget,
        reason: 'missing score card $label',
      );
    }
    expect(
      find.descendant(of: food, matching: find.text('Leading category')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: food, matching: find.text('3 pts')),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('journey-score-Nature'))).dx,
      lessThan(
        tester
            .getTopLeft(find.byKey(const ValueKey('journey-score-Culture')))
            .dx,
      ),
    );
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Spiritual'), findsOneWidget);
  });

  testWidgets('a failed visit stream shows a retry card and recovers', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          watchVisited: () => calls++ == 0
              ? Stream.error(StateError('Fixture failure'))
              : Stream.value(<String>{}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Journey DNA could not load'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Journey DNA unavailable'), findsOneWidget);
  });

  testWidgets('the dashboard opens Journey DNA using the visited catalog', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchStoredDnaScores: () => Stream.value(null),
          watchVisited: () => Stream.value({'kaski'}),
          watchDistricts: () => Stream.value([
            DistrictModel(
              id: 'kaski',
              name: 'Kaski',
              province: 'Gandaki',
              description: '',
              experienceTypes: const ['Nature', 'Adventure'],
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tile = find.byKey(const Key('dashboard-travel-style'));
    await tester.ensureVisible(tile);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(JourneyDnaScreen), findsOneWidget);
    expect(find.text('Mixed Traveler'), findsOneWidget);
    expect(find.text('Experience scores'), findsOneWidget);
    expect(find.text('Leading category'), findsNothing);
  });
}

class _DnaStore implements JourneyDnaStore {
  _DnaStore({this.canWrite = true, this.beforeSave});

  final Future<void> Function(int attempt)? beforeSave;
  int writeAttempts = 0;
  final saved = Completer<String?>();
  final owner = StreamController<bool>();
  final saves = <JourneyDnaSummary>[];

  @override
  bool isCurrentOwner = true;
  @override
  final bool canWrite;
  @override
  Stream<bool> get ownerChanges => owner.stream;
  @override
  Future<String?> load() => saved.future;

  @override
  Future<void> save(
    JourneyDnaSummary summary, {
    required bool Function() isCurrent,
  }) async {
    writeAttempts++;
    await beforeSave?.call(writeAttempts);
    if (isCurrent()) saves.add(summary);
  }
}

class _TestFirebaseAuth implements FirebaseAuth {
  @override
  User? get currentUser => _TestFirebaseUser();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TestFirestore extends Fake implements FirebaseFirestore {}

class _TestFirebaseUser implements User {
  @override
  String get uid => 'journey-dna-test-user';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
