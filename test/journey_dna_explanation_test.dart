import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/journey_dna.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/models/visit_model.dart';
import 'package:myyatra/screens/dashboard/journey_dna_screen.dart';
import 'package:myyatra/services/journey_dna_explanation_service.dart';
import 'package:myyatra/services/journey_dna_service.dart';

void main() {
  const trail = PlaceModel(
    id: 'kaski--trail',
    name: 'Lakeside Trail',
    category: 'Adventure',
    districtId: 'kaski',
    description: '',
  );

  test('fixed template explains DNA using the owner interests and visits', () {
    final dna = JourneyDna.score(
      preferences: const JourneyDnaPreferences(interests: {'Nature'}),
      visits: [
        VisitModel.forPlace(
          id: 'visit-1',
          place: trail,
          visitedAt: DateTime.utc(2026),
          rating: 4,
        ),
      ],
      places: const [trail],
    );
    final text = JourneyDnaExplanationService.templateFor(
      dna: dna,
      preferences: const JourneyDnaPreferences(interests: {'Nature'}),
      visitedDistricts: const ['Kaski'],
      visitHighlights: const ['Lakeside Trail (Kaski)'],
    );
    expect(text, contains('Nature'));
    expect(text, contains('Lakeside Trail (Kaski)'));
    expect(text, contains('Mixed Traveler'));
  });

  test('AI explanation uses interests and visits and falls back on failure', () async {
    final dna = JourneyDna.score(
      preferences: const JourneyDnaPreferences(interests: {'Nature'}),
      activityCategories: const ['Adventure'],
    );
    String? prompt;
    final ai =
        await JourneyDnaExplanationService(
          generate: (value) async {
            prompt = value;
            return 'Your Nature interest and Mustang visits explain your DNA.';
          },
        ).explain(
          dna: dna,
          preferences: const JourneyDnaPreferences(interests: {'Nature'}),
          visitedDistricts: const ['Mustang'],
          visitHighlights: const ['Kagbeni (Mustang)'],
        );
    expect(ai.usedAi, isTrue);
    expect(ai.text, contains('Nature'));
    expect(prompt, contains('"Nature"'));
    expect(prompt, contains('Kagbeni (Mustang)'));

    final fallback =
        await JourneyDnaExplanationService(
          generate: (_) async => throw StateError('AI unreachable'),
        ).explain(
          dna: dna,
          preferences: const JourneyDnaPreferences(interests: {'Nature'}),
          visitedDistricts: const ['Mustang'],
        );
    expect(fallback.usedAi, isFalse);
    expect(fallback.text, contains('Nature'));
    expect(fallback.text, contains('Mustang'));
  });

  testWidgets('explanation regenerates when DNA changes and on reopen', (
    tester,
  ) async {
    final visits = StreamController<List<VisitModel>>();
    final places = StreamController<List<PlaceModel>>();
    addTearDown(visits.close);
    addTearDown(places.close);
    final prompts = <String>[];
    final explanationService = JourneyDnaExplanationService(
      generate: (prompt) async {
        prompts.add(prompt);
        return 'Generated explanation ${prompts.length}.';
      },
    );
    final dnaService = JourneyDnaService(
      watchVisits: () => visits.stream,
      watchPlaces: () => places.stream,
      preferences: const JourneyDnaPreferences(interests: {'Nature'}),
    );
    addTearDown(dnaService.dispose);

    Widget page() => MaterialApp(
      home: JourneyDnaScreen(
        key: UniqueKey(),
        service: dnaService,
        explanationService: explanationService,
      ),
    );

    await tester.pumpWidget(page());
    places.add(const [trail]);
    visits.add(const []);
    await tester.pumpAndSettle();
    expect(prompts, hasLength(1));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('journey-dna-explanation')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Generated explanation 1.'), findsOneWidget);

    visits.add([
      VisitModel.forPlace(
        id: 'visit-1',
        place: trail,
        visitedAt: DateTime.utc(2026),
        rating: 4,
      ),
    ]);
    await tester.pumpAndSettle();
    expect(prompts, hasLength(2));
    expect(prompts.last, contains('Lakeside Trail'));
    expect(find.text('Generated explanation 2.'), findsOneWidget);

    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(prompts, hasLength(3));
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('journey-dna-explanation')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Generated explanation 3.'), findsOneWidget);
  });

  testWidgets('AI failure shows the fixed template explanation', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: JourneyDnaScreen(
          watchVisited: () => Stream.value({'kaski'}),
          watchDistricts: () => Stream.value(const []),
          preferences: const JourneyDnaPreferences(interests: {'Nature'}),
          explanationService: JourneyDnaExplanationService(
            generate: (_) async => throw StateError('AI unreachable'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('journey-dna-explanation')),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Your interests in Nature'), findsWidgets);
    expect(find.textContaining('uses your preferences only'), findsOneWidget);
  });
}
