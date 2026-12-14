import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/screens/dashboard/dashboard_screen.dart';
import 'package:myyatra/screens/dashboard/dashboard_sections.dart';
import 'package:myyatra/widgets/myyatra_logo.dart';

void main() {
  testWidgets(
    'Recommendations joins the received ID order and opens districts',
    (tester) async {
      final kaski = DistrictModel(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: '',
        experienceTypes: const ['Nature'],
      );
      final mustang = DistrictModel(
        id: 'mustang',
        name: 'Mustang',
        province: 'Gandaki',
        description: '',
        experienceTypes: const ['Nature'],
      );
      DistrictModel? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            onSignOut: () {},
            watchDistricts: () => Stream.value([kaski, mustang]),
            watchRecommendations: () =>
                Stream.value({'mustang', 'absent', 'kaski'}),
            onOpenDistrict: (district) => opened = district,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final entry = find.text('AI Recommendations');
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(find.text('Recommendations'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Mustang')).dy,
        lessThan(tester.getTopLeft(find.text('Kaski')).dy),
      );
      await tester.tap(find.text('Kaski'));
      expect(opened, same(kaski));
    },
  );

  testWidgets(
    'uses profile name, falls back to Auth, and shows live statistics',
    (tester) async {
      final names = StreamController<String?>();
      final visits = StreamController<Set<String>>();
      addTearDown(names.close);
      addTearDown(visits.close);
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            onSignOut: () {},
            authDisplayName: 'Auth Name',
            watchProfileName: () => names.stream,
            watchVisited: () => visits.stream,
          ),
        ),
      );
      expect(find.byType(MyYatraLogo), findsOneWidget);
      expect(find.text('Auth Name'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is LinearProgressIndicator &&
              widget.semanticsLabel == 'Loading travel statistics',
        ),
        findsOneWidget,
      );
      expect(find.text('0%'), findsNothing);
      names.add('Nima Sherpa');
      visits.add({
        for (final id in ['kaski', 'kaski', 'invalid']) id,
      });
      await tester.pumpAndSettle();
      expect(find.text('Nima Sherpa'), findsOneWidget);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('76'), findsOneWidget);
      expect(find.text('1%'), findsOneWidget);
      visits.add(
        NepalDistrictDirectory.districts
            .take(12)
            .map((district) => district.id)
            .toSet(),
      );
      await tester.pumpAndSettle();
      expect(find.text('65'), findsOneWidget);
      expect(find.text('16%'), findsOneWidget);
      visits.add(
        NepalDistrictDirectory.districts.map((district) => district.id).toSet(),
      );
      await tester.pumpAndSettle();
      expect(find.text('77'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      visits.add({});
      await tester.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
      names.addError(StateError('private details'));
      await tester.pumpAndSettle();
      expect(find.text('Auth Name'), findsOneWidget);
      expect(find.textContaining('private details'), findsNothing);
    },
  );

  testWidgets('recovers from a travel statistics error on retry', (
    tester,
  ) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchVisited: () => ++attempts == 1
              ? Stream.error(StateError('private details'))
              : Stream.value(<String>{}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Could not load travel progress.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('77'), findsOneWidget);
    expect(find.text('0%'), findsOneWidget);
  });

  testWidgets('Edit Profile opens the connected profile screen', (
    tester,
  ) async {
    var profileOpens = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          onOpenProfile: () => profileOpens++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Profile'));
    await tester.pumpAndSettle();
    expect(profileOpens, 1);
  });

  testWidgets(
    'connects features, directory, drawer, account and the five navigation items',
    (tester) async {
      var openedMap = 0;
      var openedSetup = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: DashboardScreen(
            onSignOut: () {},
            onExploreDistricts: () async {
              openedMap++;
            },
            onVisitedDistrictSetup: () {
              openedSetup++;
            },
            watchVisited: () => Stream.value(<String>{}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final tab in ['Home', 'Map', 'My Journey', 'Trips', 'Profile']) {
        expect(find.text(tab), findsOneWidget);
      }
      final grid = find.byType(DashboardFeatureGrid);
      for (final title in [
        'Explore Districts',
        'AI Recommendations',
        'Journey DNA',
        'Exploration Gap',
        'Plan a Trip',
        'Favourites',
      ]) {
        expect(
          find.descendant(of: grid, matching: find.text(title)),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('Explore Districts'));
      await tester.pumpAndSettle();
      expect(openedMap, 1);
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();
      expect(openedMap, 2);
      await tester.tap(find.text('See All').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI Recommendations'));
      await tester.pumpAndSettle();
      expect(
        find.text('Personalized recommendations are not available yet.'),
        findsOneWidget,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Notifications'));
      await tester.pumpAndSettle();
      expect(find.text('No notifications to show.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(find.text('My Profile'), findsOneWidget);
      expect(find.text('Manage Places'), findsNothing);
      await tester.tap(find.text('Set Up Visited Districts'));
      await tester.pumpAndSettle();
      expect(openedSetup, 1);
      await tester.tap(find.text('Trips'));
      await tester.pumpAndSettle();
      expect(find.text('Coming Soon'), findsOneWidget);
      final nav = tester.widget<DashboardNavigation>(
        find.byType(DashboardNavigation),
      );
      expect(nav.selected, 3);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Welcome Back!'), findsOneWidget);
      await tester.tap(find.text('Districts Visited'));
      await tester.pumpAndSettle();
      expect(
        find.text('Your visited districts will appear here.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'shows catalog results with factual metadata and connects details',
    (tester) async {
      final district = DistrictModel(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: '',
        experienceTypes: ['Nature'],
        travelDetails: {'bestSeason': 'Spring'},
      );
      DistrictModel? opened;
      var seeAll = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardDestinations(
              districts: Stream.value([district]),
              onSeeAll: () {
                seeAll++;
              },
              onOpen: (district) => opened = district,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Discover Nepal'), findsOneWidget);
      expect(find.text('Nature'), findsOneWidget);
      expect(find.text('Spring'), findsOneWidget);
      expect(find.byIcon(Icons.favorite_border), findsNothing);
      await tester.tap(find.text('Kaski'));
      await tester.tap(find.text('See All'));
      expect(opened, district);
      expect(seeAll, 1);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DashboardDestinations(
              districts: Stream.value([district]),
              recommendations: Stream.value(<String>{}),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Recommended for You'), findsOneWidget);
      expect(find.text('No recommendations available yet.'), findsOneWidget);
      expect(find.text('Kaski'), findsNothing);
    },
  );

  testWidgets('scrolls on a 320px screen with large accessible text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: DashboardScreen(
          onSignOut: () {},
          authDisplayName: 'A very long traveller name for accessibility',
          watchVisited: () => Stream.value(<String>{'kaski'}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final home = find.byKey(const PageStorageKey('dashboard-home'));
    await tester.scrollUntilVisible(
      find.text('Discover Nepal'),
      250,
      scrollable: find
          .descendant(of: home, matching: find.byType(Scrollable))
          .first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Discover Nepal'), findsOneWidget);
    expect(find.text('Profile').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
