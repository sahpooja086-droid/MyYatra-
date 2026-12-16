import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/district_model.dart';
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
}
