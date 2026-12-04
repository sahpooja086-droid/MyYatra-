import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/planning_preferences.dart';
import 'package:myyatra/screens/planning/recommendations_screen.dart';
import 'package:myyatra/services/recommendation_engine.dart';

void main() {
  const preferences = PlanningPreferences(
    budgetMin: 1000,
    budgetMax: 5000,
    distance: TravelDistancePreference.near,
    season: TravelSeasonPreference.winter,
    startingDistrictId: 'kaski',
    startingDistrictName: 'Kaski',
  );

  RecommendedDistrict recommendation(String id, {bool costKnown = true}) {
    final district = NepalDistrictDirectory.byId(id)!;
    return RecommendedDistrict(
      district: district,
      catalog: DistrictModel(
        id: district.id,
        name: district.name,
        province: district.province,
        description: 'Description',
        experienceTypes: const ['Culture'],
        estimatedCostMin: costKnown ? 1500 : null,
        estimatedCostMax: costKnown ? 3000 : null,
        seasonTags: const ['winter'],
      ),
      distanceKm: 42,
      budgetKnown: costKnown,
      budgetMatches: costKnown,
      seasonKnown: true,
      seasonMatches: true,
      unknownBadges: costKnown ? const [] : const ['Cost unknown'],
      reasons: const ['42 km from your starting district'],
    );
  }

  RecommendationResult result() => RecommendationResult(
    preferences: preferences,
    startingDistrict: NepalDistrictDirectory.byId('kaski')!,
    items: [
      recommendation('kathmandu'),
      recommendation('chitwan', costKnown: false),
    ],
  );

  Widget screen({
    PlanningPreferences? saved = preferences,
    ValueChanged<NepalDistrict>? onOpen,
    VoidCallback? onChange,
  }) {
    return MaterialApp(
      home: RecommendationsScreen(
        watchPreferences: () => Stream.value(saved),
        watchResults: () => Stream.value(result()),
        onChangePreferences: onChange ?? () {},
        onOpenDistrict: onOpen ?? (_) {},
      ),
    );
  }

  testWidgets('shows the saved preferences as active filters', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(screen());
    await tester.pumpAndSettle();

    expect(find.text('NPR 1,000 – 5,000'), findsOneWidget);
    expect(find.text('Near reach'), findsOneWidget);
    expect(find.text('Winter season'), findsOneWidget);
    expect(find.text('Kaski'), findsOneWidget);
    expect(find.text('2 districts match'), findsOneWidget);
    expect(find.text('Cost unknown'), findsOneWidget);
  });

  testWidgets('opens a recommended district page', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    NepalDistrict? opened;
    await tester.pumpWidget(screen(onOpen: (district) => opened = district));
    await tester.pumpAndSettle();

    final view = find.byKey(const ValueKey('recommendation-view-kathmandu'));
    await tester.ensureVisible(view);
    await tester.pumpAndSettle();
    await tester.tap(view);
    expect(opened?.id, 'kathmandu');
  });

  testWidgets('prompts for preferences when none are saved', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var changed = 0;
    await tester.pumpWidget(screen(saved: null, onChange: () => changed++));
    await tester.pumpAndSettle();

    final plan = find.byKey(const Key('recommendations-plan-button'));
    expect(plan, findsOneWidget);
    await tester.tap(plan);
    expect(changed, 1);
  });
}
