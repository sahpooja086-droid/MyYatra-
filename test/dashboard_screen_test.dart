import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/screens/dashboard/dashboard_screen.dart';
import 'package:myyatra/screens/dashboard/dashboard_sections.dart';
import 'package:myyatra/screens/dashboard/paper_dashboard.dart';
import 'package:myyatra/screens/culture/explore_culture_screen.dart';
import 'package:myyatra/widgets/less_explored_label.dart';
import 'package:myyatra/widgets/myyatra_logo.dart';

void main() {
  testWidgets(
    'Explore Culture appears below Explore Places and opens district details',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final navigator = GlobalKey<NavigatorState>();
      final kaski = DistrictModel(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: 'District fixture',
        experienceTypes: const ['Culture'],
      );
      DistrictModel? opened;
      final loadedCultureDistrictIds = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: DashboardScreen(
            onSignOut: () {},
            watchDistricts: () => Stream.value([kaski]),
            loadCulturalInfo: (districtId) async {
              loadedCultureDistrictIds.add(districtId);
              return DistrictCulturalInfo(
                districtId: districtId,
                festivals: const [
                  Festival(
                    name: 'Test festival',
                    usualMonth: 'May',
                    description: 'A verified fixture description.',
                  ),
                ],
                localDishes: const [
                  LocalDish(
                    name: 'Test dish',
                    description: 'A local fixture dish.',
                  ),
                ],
              );
            },
            onOpenDistrict: (district) {
              opened = district;
              navigator.currentState!.push<void>(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: Text('${district.name} details')),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('See All').first);
      await tester.pumpAndSettle();

      final placesTile = find.ancestor(
        of: find.text('Explore Places'),
        matching: find.byType(ListTile),
      );
      final cultureTile = find.ancestor(
        of: find.text('Explore Culture'),
        matching: find.byType(ListTile),
      );
      expect(
        find.text('Discover local festivals and traditional foods'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.temple_buddhist_outlined), findsOneWidget);
      expect(
        tester.getTopLeft(placesTile).dy,
        lessThan(tester.getTopLeft(cultureTile).dy),
      );

      await tester.tap(find.text('Explore Culture'));
      await tester.pumpAndSettle();
      expect(find.text('Explore Culture'), findsOneWidget);
      expect(find.byType(ExploreCultureScreen), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('explore-culture-kaski')));
      await tester.pumpAndSettle();
      expect(loadedCultureDistrictIds, ['kaski']);
      expect(find.text('Test festival · May'), findsOneWidget);
      expect(find.text('Test dish'), findsOneWidget);
      await tester.tap(find.byTooltip('Open Kaski details'));
      await tester.pumpAndSettle();
      expect(opened, same(kaski));
      expect(find.text('Kaski details'), findsOneWidget);
    },
  );

  testWidgets('Dashboard balances cards at standard phone width', (
    tester,
  ) async {
    // Measure with the bundled typefaces so line wrapping matches Android.
    await tester.runAsync(() async {
      for (final (family, file) in [
        ('Showcase Playfair Display', 'PlayfairDisplay'),
        ('Showcase Poppins', 'Poppins-SemiBold'),
      ]) {
        final loader = FontLoader(family)
          ..addFont(rootBundle.load('assets/showcase/fonts/$file.ttf'));
        await loader.load();
      }
    });
    await tester.binding.setSurfaceSize(const Size(412, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          authDisplayName: 'Nima',
          watchVisited: () => Stream.value({'kaski'}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1%'), findsOneWidget);
    expect(
      tester.getSize(find.byType(PaperJourneyCard)).height,
      inInclusiveRange(100, 115),
    );
    expect(
      tester.getSize(find.byType(PaperTravelStyleCard)).height,
      greaterThanOrEqualTo(100),
    );
    for (final title in [
      'Begin a Yatra',
      'For You',
      'District Map',
      'Exploration Gaps',
    ]) {
      final tile = find
          .ancestor(of: find.text(title), matching: find.byType(InkWell))
          .first;
      expect(tester.getSize(tile).height, inInclusiveRange(105, 120));
      expect(
        tester.getBottomLeft(tile).dy,
        lessThan(tester.getTopLeft(find.byType(DashboardNavigation)).dy),
      );
    }
  });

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
      final entry = find.text('For You');
      await tester.ensureVisible(entry);
      await tester.pumpAndSettle();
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
      expect(find.text('Namaste, Auth Name.'), findsOneWidget);
      expect(find.text('Loading travel history…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      names.add('Nima Sherpa');
      visits.add({
        for (final id in ['kaski', 'kaski', 'invalid']) id,
      });
      await tester.pumpAndSettle();
      expect(find.text('Namaste, Nima Sherpa.'), findsOneWidget);
      final goal = NepalDistrictDirectory.districts.length;
      expect(find.text('1 / $goal'), findsOneWidget);
      double? progress() => tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value;
      expect(progress(), closeTo(1 / goal, .0001));
      visits.add(
        NepalDistrictDirectory.districts
            .take(12)
            .map((district) => district.id)
            .toSet(),
      );
      await tester.pumpAndSettle();
      expect(progress(), closeTo(12 / goal, .0001));
      visits.add(
        NepalDistrictDirectory.districts.map((district) => district.id).toSet(),
      );
      await tester.pumpAndSettle();
      expect(progress(), 1);
      visits.add({});
      await tester.pumpAndSettle();
      expect(progress(), 0);
      names.addError(StateError('private details'));
      await tester.pumpAndSettle();
      expect(find.text('Namaste, Auth Name.'), findsOneWidget);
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
    expect(find.text('Travel history could not load'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value,
      0,
    );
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
      await tester.binding.setSurfaceSize(const Size(430, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var openedMap = 0;
      var openedSetup = 0;
      final navigator = GlobalKey<NavigatorState>();
      final kaski = DistrictModel(
        id: 'kaski',
        name: 'Kaski',
        province: 'Gandaki',
        description: 'District fixture',
        experienceTypes: const ['Nature'],
      );
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          home: DashboardScreen(
            onSignOut: () {},
            onExploreDistricts: () async {
              openedMap++;
              await navigator.currentState!.push<void>(
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(title: const Text('District map')),
                  ),
                ),
              );
            },
            onVisitedDistrictSetup: () {
              openedSetup++;
            },
            watchVisited: () => Stream.value(<String>{}),
            watchDistricts: () => Stream.value([kaski]),
            onOpenDistrict: (district) => navigator.currentState!.push<void>(
              MaterialPageRoute(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: Text('${district.name} details')),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final tab in [
        'Home',
        'Explore Places',
        'Plan',
        'Saved',
        'Profile',
      ]) {
        expect(find.text(tab), findsOneWidget);
      }
      for (final title in [
        'Begin a Yatra',
        'For You',
        'District Map',
        'Exploration Gaps',
      ]) {
        final entry = find.text(title);
        await tester.ensureVisible(entry);
        await tester.pumpAndSettle();
        expect(entry.hitTestable(), findsOneWidget);
      }
      final districts = find.text('District Map');
      await tester.ensureVisible(districts);
      await tester.tap(districts);
      await tester.pumpAndSettle();
      expect(openedMap, 1);
      expect(find.text('District map'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      final begin = find.text('Begin a Yatra');
      await tester.ensureVisible(begin);
      await tester.tap(begin);
      await tester.pumpAndSettle();
      expect(find.text('Plan Your Yatra'), findsOneWidget);
      await tester.tap(find.text('Find My Yatra'));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Explore Places'));
      await tester.pumpAndSettle();
      expect(find.text('Kaski'), findsOneWidget);
      expect(find.text('District map'), findsNothing);
      await tester.tap(find.text('Kaski'));
      await tester.pumpAndSettle();
      expect(find.text('Kaski details'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Kaski'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(openedMap, 1);
      final seeAll = find.text('See All').first;
      await tester.ensureVisible(seeAll);
      await tester.tap(seeAll);
      await tester.pumpAndSettle();
      expect(find.text('Exploration Gap'), findsOneWidget);
      expect(find.text('Favourites'), findsOneWidget);
      await tester.ensureVisible(find.text('My District Map'));
      await tester.tap(find.text('My District Map'));
      await tester.pumpAndSettle();
      expect(openedMap, 2);
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('See All').first);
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
      final home = find.byKey(const PageStorageKey('dashboard-home'));
      final scrollable = find
          .descendant(of: home, matching: find.byType(Scrollable))
          .first;
      tester.state<ScrollableState>(scrollable).position.jumpTo(0);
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
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Plan Your Yatra'), findsOneWidget);
      expect(find.text('Coming Soon'), findsNothing);
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Plan Your Yatra', skipOffstage: false), findsOneWidget);
      final nav = tester.widget<DashboardNavigation>(
        find.byType(DashboardNavigation),
      );
      expect(nav.selected, 2);
      await tester.tap(find.text('Saved'));
      await tester.pumpAndSettle();
      expect(find.text('Saved places are not available yet.'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Your Nepal Story'), findsOneWidget);
      await tester.ensureVisible(find.text('Districts Visited'));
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
    final scrollable = find
        .descendant(of: home, matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(
      find.text('Exploration Gaps'),
      160,
      scrollable: scrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('Exploration Gaps').hitTestable(), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(PaperExploreSection),
        matching: find.text('Saved Places'),
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('Discover Nepal'), findsNothing);
    expect(find.byType(DashboardDestinations), findsNothing);
    expect(find.text('Profile').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dashboard shortcut cards keep their columns aligned', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var explorationGapsOpened = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.4)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: PaperExploreSection(
              onBegin: () {},
              onRecommendations: () {},
              onDistricts: () {},
              onExplorationGaps: () => explorationGapsOpened++,
              onSeeAll: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Rect shortcut(String label) => tester.getRect(
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first,
    );

    final begin = shortcut('Begin a Yatra');
    final forYou = shortcut('For You');
    final map = shortcut('District Map');
    final gaps = shortcut('Exploration Gaps');
    expect(begin.width, closeTo(forYou.width, .1));
    expect(map.width, closeTo(gaps.width, .1));
    expect(begin.top, equals(forYou.top));
    expect(begin.right, lessThan(forYou.left));
    expect(forYou.bottom, lessThan(map.top));
    expect(map.top, equals(gaps.top));
    expect(map.right, lessThan(gaps.left));
    expect(begin.height, closeTo(forYou.height, .1));
    expect(map.height, closeTo(gaps.height, .1));
    expect(
      tester.getCenter(find.byIcon(Icons.hiking_outlined)).dx,
      closeTo(tester.getCenter(find.byIcon(Icons.map_outlined)).dx, .1),
    );
    await tester.ensureVisible(find.text('Exploration Gaps'));
    await tester.tap(find.text('Exploration Gaps'));
    expect(explorationGapsOpened, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('browse list labels less-explored districts and filters them', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DashboardDestinations(
            browse: true,
            districts: Stream.value([
              DistrictModel(
                id: 'mustang',
                name: 'Mustang',
                province: 'Gandaki',
                description: '',
                experienceTypes: const ['Nature'],
                lessExplored: true,
              ),
              DistrictModel(
                id: 'kaski',
                name: 'Kaski',
                province: 'Gandaki',
                description: '',
                experienceTypes: const ['Nature'],
              ),
            ]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mustang'), findsOneWidget);
    expect(find.text('Kaski'), findsOneWidget);
    expect(find.text(lessExploredLabelText), findsOneWidget);
    await tester.tap(find.byKey(const Key('browse-less-explored-only')));
    await tester.pumpAndSettle();
    expect(find.text('Mustang'), findsOneWidget);
    expect(find.text('Kaski'), findsNothing);
  });

  testWidgets('bottom navigation labels and icons share aligned slots', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(1.5)),
          child: child!,
        ),
        home: Scaffold(
          bottomNavigationBar: DashboardNavigation(
            selected: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final item in find.byType(InkWell).evaluate()) {
      final box = item.renderObject! as RenderBox;
      expect(box.size.width, greaterThanOrEqualTo(48));
      expect(box.size.height, greaterThanOrEqualTo(48));
    }
    final labelCenters = [
      for (final label in [
        'Home',
        'Explore Places',
        'Plan',
        'Saved',
        'Profile',
      ])
        tester.getCenter(find.text(label)),
    ];
    final iconCenters = [
      for (final icon in [
        Icons.home,
        Icons.landscape_outlined,
        Icons.calendar_month_outlined,
        Icons.bookmark_outline,
        Icons.person_outline,
      ])
        tester.getCenter(find.byIcon(icon)),
    ];
    expect(
      labelCenters.map((point) => point.dy),
      everyElement(closeTo(labelCenters.first.dy, .1)),
    );
    expect(
      iconCenters.map((point) => point.dy),
      everyElement(closeTo(iconCenters.first.dy, .1)),
    );
    expect(tester.takeException(), isNull);
  });
}
