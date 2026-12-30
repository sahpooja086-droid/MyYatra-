import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/recommendation_filters.dart';
import 'package:myyatra/screens/recommendations/recommendations_screen.dart';
import 'package:myyatra/widgets/less_explored_label.dart';

DistrictModel _district(String id, String name, String category) =>
    DistrictModel(
      id: id,
      name: name,
      province: 'Gandaki',
      description: 'Fixture',
      experienceTypes: [category],
    );

final _ranked = [
  RankedRecommendation(
    district: _district('manang', 'Manang', 'Adventure'),
    estimatedBudget: const RecommendationBudget(
      minimumNpr: 4000,
      maximumNpr: 8000,
    ),
    distanceByOrigin: const {'kaski': RecommendationDistance.far},
    seasons: const {RecommendationSeason.autumn},
  ),
  RankedRecommendation(
    district: _district('kaski', 'Kaski', 'Nature'),
    estimatedBudget: const RecommendationBudget(
      minimumNpr: 2000,
      maximumNpr: 4000,
    ),
    distanceByOrigin: const {'kaski': RecommendationDistance.near},
    seasons: const {RecommendationSeason.spring},
  ),
  RankedRecommendation(district: _district('mustang', 'Mustang', 'Culture')),
];

final _withLessExplored = [
  RankedRecommendation(
    district: DistrictModel(
      id: 'manang',
      name: 'Manang',
      province: 'Gandaki',
      description: 'Fixture',
      experienceTypes: const ['Adventure'],
      lessExplored: true,
    ),
  ),
  RankedRecommendation(district: _district('kaski', 'Kaski', 'Nature')),
];

const _saved = RecommendationFilters(
  budget: RecommendationBudget(maximumNpr: 3000),
  distance: RecommendationDistance.near,
  originDistrictId: 'kaski',
  season: RecommendationSeason.spring,
);

void main() {
  testWidgets(
    'recommendation card fetches matching district culture only when expanded',
    (tester) async {
      final recommended = DistrictModel(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: 'Fixture',
        experienceTypes: const ['Culture'],
      );
      final requestedIds = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationsScreen(
            watchRanked: () =>
                Stream.value([RankedRecommendation(district: recommended)]),
            loadCulturalInfo: (districtId) async {
              requestedIds.add(districtId);
              return DistrictCulturalInfo(
                districtId: districtId,
                festivals: const [
                  Festival(
                    name: 'Test festival',
                    usualMonth: 'May',
                    description: 'Festival details.',
                  ),
                ],
                localDishes: const [
                  LocalDish(name: 'Test dish', description: 'Food details.'),
                ],
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Test festival'), findsNothing);
      expect(requestedIds, isEmpty);
      await tester.tap(find.text('Festival and food preview'));
      await tester.pumpAndSettle();
      expect(requestedIds, ['kaski']);
      expect(find.text('Test festival · May'), findsOneWidget);
      expect(find.text('Festival details.'), findsOneWidget);
      expect(find.text('Test dish'), findsOneWidget);
      expect(find.text('Food details.'), findsOneWidget);
    },
  );

  testWidgets(
    'recommendation culture is district scoped and omits empty groups',
    (tester) async {
      final requestedIds = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationsScreen(
            watchRanked: () => Stream.value([
              RankedRecommendation(
                district: _district('kaski', 'Kaski', 'Culture'),
              ),
              RankedRecommendation(
                district: _district('mustang', 'Mustang', 'Nature'),
              ),
            ]),
            loadCulturalInfo: (districtId) async {
              requestedIds.add(districtId);
              return districtId == 'kaski'
                  ? const DistrictCulturalInfo(
                      districtId: 'kaski',
                      localDishes: [LocalDish(name: 'Kaski dish')],
                    )
                  : const DistrictCulturalInfo(districtId: 'mustang');
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('recommendation-culture-kaski')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kaski dish'), findsOneWidget);
      expect(find.text('Festivals'), findsNothing);
      expect(requestedIds, ['kaski']);
      await tester.tap(
        find.byKey(const ValueKey('recommendation-culture-mustang')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kaski dish'), findsOneWidget);
      expect(find.text('Festivals'), findsNothing);
      expect(find.text('Local food'), findsOneWidget);
      expect(
        find.text(
          'Cultural information is not available for this district yet.',
        ),
        findsOneWidget,
      );
      expect(requestedIds, ['kaski', 'mustang']);
    },
  );

  testWidgets(
    'recommendation cultural loading and errors stay inside the card',
    (tester) async {
      final load = Completer<DistrictCulturalInfo?>();
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationsScreen(
            watchRanked: () => Stream.value([
              RankedRecommendation(
                district: _district('kaski', 'Kaski', 'Nature'),
              ),
            ]),
            loadCulturalInfo: (_) => load.future,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Festival and food preview'));
      await tester.pump();
      expect(
        find.byKey(const Key('recommendation-culture-loading')),
        findsOneWidget,
      );
      load.completeError(StateError('permission denied'));
      await tester.pumpAndSettle();
      expect(find.text('Kaski'), findsOneWidget);
      expect(
        find.text('Cultural information is temporarily unavailable.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('live defaults update until the traveler edits their filters', (
    tester,
  ) async {
    final preferences = StreamController<RecommendationFilters>();
    addTearDown(preferences.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RecommendationsScreen(
          watchRanked: () => Stream.value(_ranked),
          watchPreferences: () => preferences.stream,
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    preferences.add(const RecommendationFilters());
    await tester.pumpAndSettle();
    expect(find.text('Manang'), findsOneWidget);
    preferences.add(
      const RecommendationFilters(
        preferredExperiences: {'Adventure', 'Nature'},
        season: RecommendationSeason.autumn,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Manang'), findsOneWidget);
    expect(find.text('Kaski'), findsNothing);
    await _sheet(tester);
    await _tapVisible(tester, 'Clear All');
    preferences.add(_saved);
    await tester.pumpAndSettle();
    expect(find.text('Manang'), findsOneWidget);
    expect(find.text('Mustang'), findsOneWidget);
    await _sheet(tester);
    await _tapVisible(tester, 'Reset to saved preferences');
    expect(find.text('Kaski'), findsOneWidget);
    expect(find.text('Manang'), findsNothing);
  });

  test('budget, distance, season, and category filters work independently', () {
    const cases = [
      (
        RecommendationFilters(budget: RecommendationBudget(maximumNpr: 3999)),
        ['kaski'],
      ),
      (
        RecommendationFilters(
          distance: RecommendationDistance.far,
          originDistrictId: 'kaski',
        ),
        ['manang'],
      ),
      (RecommendationFilters(season: RecommendationSeason.spring), ['kaski']),
      (RecommendationFilters(experience: 'Culture'), ['mustang']),
    ];
    for (final (filters, expected) in cases) {
      expect(
        _ranked.where(filters.matches).map((item) => item.district.id),
        expected,
      );
    }
  });

  test(
    'combined filters preserve the supplied order and include range edges',
    () {
      const both = RecommendationFilters(
        budget: RecommendationBudget(minimumNpr: 4000, maximumNpr: 4000),
      );
      expect(_ranked.where(both.matches).map((item) => item.district.id), [
        'manang',
        'kaski',
      ]);
      expect(_ranked.where(_saved.withExperience('Nature').matches), [
        _ranked[1],
      ]);
      expect(_ranked.where(_saved.withExperience('Culture').matches), isEmpty);
    },
  );

  test('less-explored toggle keeps only labelled districts', () {
    const filters = RecommendationFilters(lessExploredOnly: true);
    expect(filters.isActive, isTrue);
    expect(
      _withLessExplored.where(filters.matches).map((item) => item.district.id),
      ['manang'],
    );
    expect(const RecommendationFilters().matches(_withLessExplored[1]), isTrue);
  });

  testWidgets(
    'less-explored label explains its source and filter keeps only tagged districts',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationsScreen(
            watchRanked: () => Stream.value(_withLessExplored),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(lessExploredLabelText), findsOneWidget);
      expect(find.text('Kaski'), findsOneWidget);
      await tester.tap(find.byTooltip('About less-explored label'));
      await tester.pumpAndSettle();
      expect(find.text(lessExploredInfoNote), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await _sheet(tester);
      final toggle = find.byKey(const Key('less-explored-only-switch'));
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await _tapVisible(tester, 'Apply Filters');
      expect(find.text('Manang'), findsOneWidget);
      expect(find.text('Kaski'), findsNothing);
    },
  );

  test('missing metadata and wrong origins never satisfy active filters', () {
    final unknown = _ranked.last;
    expect(const RecommendationFilters().matches(unknown), isTrue);
    expect(
      const RecommendationFilters(distance: RecommendationDistance.near)
          .matches(_ranked[1]),
      isFalse,
    );
    expect(
      const RecommendationFilters(
        distance: RecommendationDistance.near,
        originDistrictId: 'mustang',
      ).matches(_ranked[1]),
      isFalse,
    );
    expect(
      const RecommendationFilters(
        distance: RecommendationDistance.near,
        originDistrictId: 'kaski',
      ).matches(unknown),
      isFalse,
    );
    expect(
      const RecommendationFilters(season: RecommendationSeason.spring)
          .matches(unknown),
      isFalse,
    );
    expect(
      const RecommendationBudget(maximumNpr: 3000)
          .overlaps(unknown.estimatedBudget),
      isFalse,
    );
    expect(
      const RecommendationBudget(maximumNpr: 3000)
          .overlaps(const RecommendationBudget(minimumNpr: 1000)),
      isFalse,
    );
    expect(
      const RecommendationBudget(maximumNpr: 3000).overlaps(
        const RecommendationBudget(minimumNpr: 3500, maximumNpr: 2000),
      ),
      isFalse,
    );
  });

  testWidgets(
    'saved defaults apply on opening; Clear All and Reset restore lists',
    (tester) async {
      final defaults = Completer<RecommendationFilters?>();
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationsScreen(
            watchRanked: () => Stream.value(_ranked),
            loadPreferences: () => defaults.future,
          ),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Manang'), findsNothing);
      defaults.complete(_saved);
      await tester.pumpAndSettle();
      expect(find.text('Kaski'), findsOneWidget);
      expect(find.text('Manang'), findsNothing);

      await _sheet(tester);
      await _tapVisible(tester, 'Clear All');
      expect(find.text('Manang'), findsOneWidget);
      expect(find.text('Mustang'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Manang')).dy,
        lessThan(tester.getTopLeft(find.text('Kaski')).dy),
      );

      await _sheet(tester);
      await _tapVisible(tester, 'Reset to saved preferences');
      expect(find.text('Kaski'), findsOneWidget);
      expect(find.text('Mustang'), findsNothing);
    },
  );

  testWidgets(
    'sheet Apply intersects with a category and empty state is helpful',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationsScreen(watchRanked: () => Stream.value(_ranked)),
        ),
      );
      await tester.pumpAndSettle();
      final culture = find.widgetWithText(FilterChip, 'Culture');
      await tester.ensureVisible(culture);
      await tester.tap(culture);
      await tester.pumpAndSettle();
      expect(find.text('Mustang'), findsOneWidget);
      expect(find.text('Kaski'), findsNothing);
      await _sheet(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Maximum budget'),
        '3000',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await _tapVisible(tester, 'Apply Filters');
      expect(
        find.textContaining('No recommendations match your filters'),
        findsOneWidget,
      );
      await _tapVisible(tester, 'All');
      expect(find.text('Kaski'), findsOneWidget);
      expect(find.text('Manang'), findsNothing);
    },
  );

  testWidgets('explains when active filters need missing catalog metadata', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RecommendationsScreen(
          watchRanked: () => Stream.value([
            RankedRecommendation(
              district: _district('unknown-cost', 'Unknown cost', 'Nature'),
            ),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _sheet(tester);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Maximum budget'),
      '2500',
    );
    await _tapVisible(tester, 'Apply Filters');

    expect(
      find.textContaining('verified cost ranges are missing'),
      findsOneWidget,
    );
    expect(find.text('No recommendations match your filters.'), findsNothing);
  });

  testWidgets('distance requires an origin and season selection applies', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: RecommendationsScreen(watchRanked: () => Stream.value(_ranked)),
      ),
    );
    await tester.pumpAndSettle();
    await _sheet(tester);
    await _tapVisible(tester, 'Far');
    await _tapVisible(tester, 'Apply Filters');
    expect(find.text('Choose a starting district.'), findsOneWidget);
    await _tapVisible(tester, 'Starting district');
    final kaski = find.widgetWithText(DropdownMenuItem<String>, 'Kaski');
    await tester.scrollUntilVisible(
      kaski,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(
      find.descendant(of: kaski, matching: find.text('Kaski')).hitTestable(),
    );
    await tester.pumpAndSettle();
    await _tapVisible(tester, 'Autumn');
    await _tapVisible(tester, 'Apply Filters');
    expect(find.text('Manang'), findsOneWidget);
    expect(find.text('Kaski'), findsNothing);
  });

  testWidgets('unavailable, loading, and retry states are distinct', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: RecommendationsScreen()));
    await tester.pumpAndSettle();
    expect(
      find.text('Personalized recommendations are not available yet.'),
      findsOneWidget,
    );

    final stream = StreamController<List<RankedRecommendation>>();
    addTearDown(stream.close);
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RecommendationsScreen(
          key: const ValueKey('connected'),
          watchRanked: () =>
              attempts++ == 0 ? stream.stream : Stream.value(_ranked),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    stream.addError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Recommendations could not be loaded.'), findsOneWidget);
    await _tapVisible(tester, 'Retry');
    expect(find.text('Manang'), findsOneWidget);
  });

  testWidgets(
    'asks to finish setup first and unlocks recommendations once complete',
    (tester) async {
      final setup = StreamController<bool>();
      addTearDown(setup.close);
      var finishTapped = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: RecommendationsScreen(
            watchRanked: () => Stream.value(_ranked),
            watchSetupComplete: () => setup.stream,
            onFinishSetup: () => finishTapped++,
          ),
        ),
      );
      await tester.pump();
      setup.add(false);
      await tester.pumpAndSettle();
      expect(find.text('Finish your setup first'), findsOneWidget);
      expect(find.text('Manang'), findsNothing);
      await _tapVisible(tester, 'Finish setup');
      expect(finishTapped, 1);

      setup.add(true);
      await tester.pumpAndSettle();
      expect(find.text('Finish your setup first'), findsNothing);
      expect(find.text('Manang'), findsOneWidget);
    },
  );

  testWidgets('narrow large-text layout and district navigation work', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Builder(
          builder: (context) => RecommendationsScreen(
            watchRanked: () => Stream.value(_ranked),
            onOpenDistrict: (district) => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    Scaffold(body: Text('Detail: ${district.name}')),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _sheet(tester);
    await _tapVisible(tester, 'Apply Filters');
    await _tapVisible(tester, 'Manang');
    expect(find.text('Detail: Manang'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _sheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Filter recommendations'));
  await tester.pumpAndSettle();
}

Future<void> _tapVisible(WidgetTester tester, String label) async {
  final finder = find.text(label);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
