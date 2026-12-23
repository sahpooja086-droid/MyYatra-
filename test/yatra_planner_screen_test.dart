import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/journey_record_model.dart';
import 'package:myyatra/models/recommendation_filters.dart';
import 'package:myyatra/screens/recommendations/yatra_planner_screen.dart';

void main() {
  DistrictModel district(String id, List<String> categories, String season) =>
      DistrictModel(
        id: id,
        name: id,
        province: 'Bagmati',
        description: '',
        experienceTypes: categories,
        travelDetails: {'bestSeason': season},
      );

  testWidgets(
    'planning a result requires explicit confirmation and saves one planned trip',
    (tester) async {
      final saved = <JourneyRecordModel>[];
      await tester.pumpWidget(
        MaterialApp(
          home: YatraPlannerScreen(
            watchRanked: () => Stream.value([
              RankedRecommendation(
                district: district('Kaski', ['Nature'], 'Spring'),
              ),
            ]),
            saveTrip: (trip) async {
              saved.add(trip);
            },
          ),
        ),
      );
      await tester.ensureVisible(find.text('Find My Yatra'));
      await tester.tap(find.text('Find My Yatra'));
      await tester.pumpAndSettle();
      final requirements = find.text('Tickets and permits');
      await tester.ensureVisible(requirements);
      await tester.pumpAndSettle();
      await tester.tap(requirements);
      await tester.pumpAndSettle();
      expect(find.text('Information Unavailable'), findsNWidgets(2));
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      final button = find.byTooltip('Plan trip to Kaski');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(saved, isEmpty);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved.single.destination, 'Kaski');
      expect(saved.single.status, JourneyRecordStatus.planned);
    },
  );

  testWidgets('ticket access scrolls on small screens without opening a trip', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            textScaler: TextScaler.linear(1.3),
          ),
          child: YatraPlannerScreen(
            watchRanked: () => Stream.value([
              for (final name in [
                'Kaski',
                'Nawalparasi (Bardaghat Susta East)',
              ])
                RankedRecommendation(
                  district: district(name, ['Nature'], 'Spring'),
                ),
            ]),
            onOpenDistrict: (_) => fail('Unexpected district navigation'),
            saveTrip: (_) async => fail('Unexpected trip save'),
          ),
        ),
      ),
    );
    for (final action in [
      find.text('Find My Yatra'),
      find.text('Tickets and permits').last,
    ]) {
      await tester.scrollUntilVisible(
        action,
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(action);
      await tester.pumpAndSettle();
    }
    expect(find.text('Information Unavailable'), findsNWidgets(2));
    expect(find.textContaining('Free'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'trip experience and supported catalog season filter results locally',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: YatraPlannerScreen(
            watchRanked: () => Stream.value([
              RankedRecommendation(
                district: district('nature', ['Nature'], 'Spring'),
              ),
              RankedRecommendation(
                district: district('culture', ['Culture'], 'Autumn'),
              ),
              RankedRecommendation(
                district: district('springCulture', ['Culture'], 'Spring'),
              ),
              RankedRecommendation(
                district: district('autumnNature', ['Nature'], 'Autumn'),
              ),
            ]),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Select experience.
      final experienceDropdown = find
          .byType(DropdownButtonFormField<String>)
          .at(1);

      await tester.ensureVisible(experienceDropdown);
      await tester.tap(experienceDropdown);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Culture').last);
      await tester.pumpAndSettle();

      // Select season.
      final seasonDropdown = find.byType(
        DropdownButtonFormField<RecommendationSeason>,
      );

      await tester.ensureVisible(seasonDropdown);
      await tester.tap(seasonDropdown);
      await tester.pumpAndSettle();

      await tester.tap(find.text('autumn').last);
      await tester.pumpAndSettle();

      // Generate trip recommendations.
      final searchButton = find.text('Find My Yatra');

      await tester.ensureVisible(searchButton);
      await tester.tap(searchButton);
      await tester.pumpAndSettle();

      // Verify filtered results.
      expect(find.text('culture'), findsOneWidget);
      expect(find.text('nature'), findsNothing);
      expect(find.text('springCulture'), findsNothing);
      expect(find.text('autumnNature'), findsNothing);

      expect(
        find.textContaining('Budget and duration filters are unavailable'),
        findsOneWidget,
      );
    },
  );

  testWidgets('starting district is excluded from its destination results', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: YatraPlannerScreen(
          watchRanked: () => Stream.value([
            RankedRecommendation(
              district: district('kathmandu', ['Culture'], 'Spring'),
            ),
            RankedRecommendation(
              district: district('kaski', ['Nature'], 'Spring'),
            ),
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

    expect(find.text('kaski'), findsOneWidget);
    expect(find.text('kathmandu'), findsNothing);
    expect(
      find.textContaining('Distance ranking is unavailable'),
      findsOneWidget,
    );
  });
}
