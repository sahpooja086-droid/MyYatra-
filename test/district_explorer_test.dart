import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_boundaries.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/screens/districts/district_detail_screen.dart';
import 'package:myyatra/screens/districts/district_map_screen.dart';
import 'package:myyatra/widgets/less_explored_label.dart';
import 'package:myyatra/widgets/showcase_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the bundled map has usable paths for every canonical district',
    () async {
      final boundaries = await NepalDistrictMapBoundaries.load();
      final paths = boundaries.project(const Size(360, 260));
      expect(
        paths.keys,
        unorderedEquals(
          NepalDistrictDirectory.districts.map((district) => district.id),
        ),
      );
      expect(paths.values.every((path) => !path.getBounds().isEmpty), isTrue);
    },
  );

  testWidgets(
    'the map offers district selection, status and detail navigation',
    (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.625;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? opened;
      await tester.pumpWidget(
        MaterialApp(
          home: DistrictMapScreen(
            watchDistricts: () => Stream.value(const []),
            watchVisited: () => Stream.value({'kaski'}),
            watchRecommendations: () => Stream.value({'kaski'}),
            onOpenDistrict: (district) => opened = district.id,
          ),
        ),
      );
      final boundaries = (await tester.runAsync(
        NepalDistrictMapBoundaries.load,
      ))!;
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('1 of 77 districts visited'), findsOneWidget);
      for (final label in ['Visited', 'Recommended', 'Unexplored']) {
        expect(find.text(label), findsOneWidget);
      }
      final map = tester.getRect(find.byType(InteractiveViewer));
      final transform = tester
          .widget<InteractiveViewer>(find.byType(InteractiveViewer))
          .transformationController!;
      final left = await tester.startGesture(map.center - const Offset(30, 0));
      final right = await tester.startGesture(map.center + const Offset(30, 0));
      await left.moveBy(const Offset(-60, 0));
      await right.moveBy(const Offset(60, 0));
      await tester.pump();
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(1));
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      final beforeDrag = transform.value.getTranslation().x;
      final drag = await tester.startGesture(map.center);
      for (var step = 0; step < 8; step++) {
        await drag.moveBy(const Offset(12, 0));
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(transform.value.getTranslation().x, isNot(beforeDrag));
      await drag.up();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Reset map view'));
      await tester.pumpAndSettle();
      final path = boundaries.project(map.size)['kaski']!;
      final bounds = path.getBounds();
      final point = [
        for (var y = bounds.top; y < bounds.bottom; y++)
          for (var x = bounds.left; x < bounds.right; x++) Offset(x, y),
      ].firstWhere(path.contains);
      await tester.tapAt(map.topLeft + point);
      await tester.pumpAndSettle();
      final open = find.text('View district page');
      await tester.ensureVisible(open);
      await tester.pumpAndSettle();
      await tester.tap(open);
      expect(opened, 'kaski');
    },
  );

  testWidgets(
    'district detail shows catalog travel fields and records visits',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final district = NepalDistrictDirectory.byId('kaski')!;
      final visits = StreamController<Set<String>>();
      addTearDown(visits.close);
      var saves = 0;
      (String, DateTime, int)? recordedPlace;
      await tester.pumpWidget(
        MaterialApp(
          home: DistrictDetailScreen(
            district: district,
            watchDistrict: () => Stream.value(
              DistrictModel(
                id: district.id,
                name: district.name,
                province: district.province,
                description: 'Walk beside the lake.',
                experienceTypes: const ['Nature'],
                estimatedCostUpdatedAt: DateTime(2026, 10, 1),
                travelDetails: const {
                  'estimatedCost': '1,000 to 2,000',
                  'transportNotes': 'Local bus',
                  'festivals': 'Festival in October',
                },
              ),
            ),
            watchPlaces: () => Stream.value(const [
              PlaceModel(
                id: 'kaski--phewa-lake',
                name: 'Phewa Lake',
                category: 'Adventure',
                districtId: 'kaski',
                description: 'A lake in Pokhara.',
                imageUrl: 'file:///invalid-image.png',
              ),
              PlaceModel(
                id: 'baglung--kalika-temple',
                name: 'Baglung Kalika Temple',
                category: 'Religious/Spiritual',
                districtId: 'baglung',
                description: 'A temple in Baglung.',
              ),
            ]),
            watchVisited: () => visits.stream,
            onMarkVisited: () async {
              saves++;
              visits.add({'kaski'});
            },
            onRecordPlaceVisit: (id, date, rating) async {
              recordedPlace = (id, date, rating);
            },
          ),
        ),
      );
      visits.add({});
      await tester.pumpAndSettle();
      expect(find.text('Walk beside the lake.'), findsOneWidget);
      expect(find.text('Nature'), findsOneWidget);
      expect(find.textContaining('Cost updated'), findsOneWidget);
      expect(find.text('Local bus'), findsOneWidget);
      expect(find.text('Festival in October'), findsNothing);
      expect(find.text('Local food'), findsNothing);
      expect(find.text(DistrictModel.unavailableInformation), findsOneWidget);
      await tester.tap(find.text('Mark as visited'));
      await tester.pumpAndSettle();
      expect(saves, 1);
      expect(find.text('Visited'), findsOneWidget);
      visits.add({});
      await tester.pumpAndSettle();
      expect(find.text('Mark as visited'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Phewa Lake'), 250);
      expect(find.text('A lake in Pokhara.'), findsOneWidget);
      expect(find.text('Adventure'), findsOneWidget);
      expect(find.byType(ShowcaseThumbnail), findsOneWidget);
      expect(find.text('Baglung Kalika Temple'), findsNothing);
      await tester.tap(find.text('Record a place visit'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.tap(find.text('Place'));
      await tester.pumpAndSettle();
      expect(find.text('Baglung Kalika Temple'), findsNothing);
      await tester.tap(find.text('Phewa Lake').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rating'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('4 out of 5').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save visit'));
      await tester.pumpAndSettle();
      expect(recordedPlace?.$1, 'kaski--phewa-lake');
      expect(recordedPlace?.$2, DateUtils.dateOnly(DateTime.now()));
      expect(recordedPlace?.$3, 4);
    },
  );

  testWidgets('district cultural section displays both fetched collections', (
    tester,
  ) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => Stream.value(
            DistrictModel(
              id: district.id,
              name: district.name,
              province: district.province,
              description: 'Lake district',
              experienceTypes: const ['Culture'],
            ),
          ),
          watchCulturalInfo: (districtId) => Stream.value(
            DistrictCulturalInfo(
              districtId: districtId,
              festivals: const [
                Festival(
                  name: 'Test festival',
                  usualMonth: 'October',
                  description: 'Festival note',
                ),
              ],
              localDishes: const [
                LocalDish(name: 'Test dish', description: 'Dish note'),
              ],
            ),
          ),
          watchPlaces: () => Stream.value(const []),
          watchVisited: () => Stream.value(const {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('district-cultural-information')),
      findsOneWidget,
    );
    expect(find.text('Test festival · October'), findsOneWidget);
    expect(find.text('Festival note'), findsOneWidget);
    expect(find.text('Test dish'), findsOneWidget);
    expect(find.text('Dish note'), findsOneWidget);
  });

  testWidgets('district cultural section stays hidden when lists are empty', (
    tester,
  ) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => Stream.value(
            DistrictModel(
              id: district.id,
              name: district.name,
              province: district.province,
              description: 'Lake district',
              experienceTypes: const ['Nature'],
            ),
          ),
          watchCulturalInfo: (districtId) =>
              Stream.value(DistrictCulturalInfo(districtId: districtId)),
          watchPlaces: () => Stream.value(const []),
          watchVisited: () => Stream.value(const {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const Key('district-cultural-information')),
      findsNothing,
    );
  });

  testWidgets('district culture shows only the collection that has data', (
    tester,
  ) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => Stream.value(
            DistrictModel(
              id: district.id,
              name: district.name,
              province: district.province,
              description: 'Lake district',
              experienceTypes: const ['Culture'],
            ),
          ),
          watchCulturalInfo: (districtId) => Stream.value(
            DistrictCulturalInfo(
              districtId: districtId,
              localDishes: const [LocalDish(name: 'Only dish')],
            ),
          ),
          watchPlaces: () => Stream.value(const []),
          watchVisited: () => Stream.value(const {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Local food'), findsOneWidget);
    expect(find.text('Only dish'), findsOneWidget);
    expect(find.text('Festivals'), findsNothing);
  });

  testWidgets('district culture can show festivals without local foods', (
    tester,
  ) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => Stream.value(
            DistrictModel(
              id: district.id,
              name: district.name,
              province: district.province,
              description: 'Lake district',
              experienceTypes: const ['Culture'],
            ),
          ),
          watchCulturalInfo: (districtId) => Stream.value(
            DistrictCulturalInfo(
              districtId: districtId,
              festivals: const [
                Festival(name: 'Only festival', usualMonth: 'May'),
              ],
            ),
          ),
          watchPlaces: () => Stream.value(const []),
          watchVisited: () => Stream.value(const {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Festivals'), findsOneWidget);
    expect(find.text('Only festival · May'), findsOneWidget);
    expect(find.text('Local food'), findsNothing);
  });

  testWidgets('district culture loading and errors do not block places', (
    tester,
  ) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    final culture = StreamController<DistrictCulturalInfo?>();
    addTearDown(culture.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => Stream.value(
            DistrictModel(
              id: district.id,
              name: district.name,
              province: district.province,
              description: 'Lake district',
              experienceTypes: const ['Culture'],
            ),
          ),
          watchCulturalInfo: (_) => culture.stream,
          watchPlaces: () => Stream.value(const []),
          watchVisited: () => Stream.value(const {}),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('district-culture-loading')), findsOneWidget);
    culture.addError(StateError('permission denied'));
    await tester.pumpAndSettle();
    expect(
      find.text('Cultural information is temporarily unavailable.'),
      findsOneWidget,
    );
    expect(find.text('Places to visit'), findsOneWidget);
    expect(
      find.text('No places are listed for this district yet.'),
      findsOneWidget,
    );
  });

  testWidgets('invalid district IDs are rejected before opening data streams', (
    tester,
  ) async {
    var districtReads = 0;
    var placeReads = 0;
    var visitReads = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: const NepalDistrict(id: '', name: '', province: ''),
          watchDistrict: () {
            districtReads++;
            return const Stream.empty();
          },
          watchPlaces: () {
            placeReads++;
            return const Stream.empty();
          },
          watchVisited: () {
            visitReads++;
            return const Stream.empty();
          },
        ),
      ),
    );

    expect(find.text('This district could not be opened.'), findsOneWidget);
    expect(districtReads, 0);
    expect(placeReads, 0);
    expect(visitReads, 0);
  });

  testWidgets(
    'missing district record is distinct from optional missing data',
    (tester) async {
      final district = NepalDistrictDirectory.byId('kaski')!;
      await tester.pumpWidget(
        MaterialApp(
          home: DistrictDetailScreen(
            district: district,
            watchDistrict: () => Stream.value(null),
            watchPlaces: () => Stream.value(const []),
            watchVisited: () => Stream.value(const {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('District information is not available yet.'),
        findsOneWidget,
      );
      expect(find.text('About'), findsNothing);
      expect(
        find.text('No places are listed for this district yet.'),
        findsOneWidget,
      );
      expect(find.text('Kaski'), findsNWidgets(2));
      expect(find.text('Gandaki'), findsOneWidget);
    },
  );

  testWidgets('district and place stream failures can be retried', (
    tester,
  ) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    final model = DistrictModel(
      id: 'kaski',
      name: 'Kaski',
      province: 'Gandaki',
      description: 'A verified description.',
      experienceTypes: const ['Nature'],
    );
    var districtAttempts = 0;
    var placeAttempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => ++districtAttempts == 1
              ? Stream.error(StateError('temporary read failure'))
              : Stream.value(model),
          watchPlaces: () => ++placeAttempts == 1
              ? Stream.error(StateError('temporary read failure'))
              : Stream.value(const []),
          watchVisited: () => Stream.value(const {}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('district-info-retry')), findsOneWidget);
    expect(find.byKey(const Key('district-places-retry')), findsOneWidget);

    await tester.tap(find.byKey(const Key('district-info-retry')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('district-places-retry')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('district-places-retry')));
    await tester.pumpAndSettle();

    expect(find.text('A verified description.'), findsOneWidget);
    expect(
      find.text('No places are listed for this district yet.'),
      findsOneWidget,
    );
    expect(districtAttempts, 2);
    expect(placeAttempts, 2);
  });

  testWidgets('district page rejects a mismatched catalog record', (
    tester,
  ) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    final places = StreamController<List<PlaceModel>>();
    final visits = StreamController<Set<String>>();
    addTearDown(places.close);
    addTearDown(visits.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => Stream.value(
            DistrictModel(
              id: 'baglung',
              name: 'Baglung',
              province: 'Gandaki',
              description: 'A different district record.',
              experienceTypes: const [],
            ),
          ),
          watchPlaces: () => places.stream,
          watchVisited: () => visits.stream,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('district-info-id-mismatch')), findsOneWidget);
    expect(find.byKey(const Key('district-places-loading')), findsOneWidget);
    expect(find.byKey(const Key('district-visited-loading')), findsOneWidget);
  });

  testWidgets(
    'district, places and visit status show while their streams load',
    (tester) async {
      final district = NepalDistrictDirectory.byId('kaski')!;
      final details = StreamController<DistrictModel?>();
      final places = StreamController<List<PlaceModel>>();
      final visits = StreamController<Set<String>>();
      addTearDown(details.close);
      addTearDown(places.close);
      addTearDown(visits.close);
      await tester.pumpWidget(
        MaterialApp(
          home: DistrictDetailScreen(
            district: district,
            watchDistrict: () => details.stream,
            watchPlaces: () => places.stream,
            watchVisited: () => visits.stream,
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('district-info-loading')), findsOneWidget);
      expect(find.byKey(const Key('district-places-loading')), findsOneWidget);
      expect(find.byKey(const Key('district-visited-loading')), findsOneWidget);
    },
  );

  testWidgets('map summary shows less-explored label with its source note', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictMapScreen(
          watchDistricts: () => Stream.value([
            DistrictModel(
              id: 'kaski',
              name: 'Kaski',
              province: 'Gandaki',
              description: 'A district.',
              experienceTypes: const ['Nature'],
              lessExplored: true,
            ),
          ]),
          watchVisited: () => Stream.value(const <String>{}),
          watchRecommendations: () => Stream.value(const <String>{}),
          onOpenDistrict: (_) {},
        ),
      ),
    );
    await tester.runAsync(NepalDistrictMapBoundaries.load);
    await tester.pumpAndSettle();
    final dropdown = find.byType(DropdownButton<NepalDistrict>);
    await tester.ensureVisible(dropdown);
    await tester.pumpAndSettle();
    await tester.tap(dropdown);
    await tester.pumpAndSettle();
    final kaski = find.widgetWithText(DropdownMenuItem<NepalDistrict>, 'Kaski');
    await tester.scrollUntilVisible(
      kaski,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(
      find.descendant(of: kaski, matching: find.text('Kaski')).hitTestable(),
    );
    await tester.pumpAndSettle();

    expect(find.text(lessExploredLabelText), findsOneWidget);
    await tester.tap(find.byTooltip('About less-explored label'));
    await tester.pumpAndSettle();
    expect(find.text(lessExploredInfoNote), findsOneWidget);
  });

  testWidgets('district detail shows the less-explored label', (tester) async {
    final district = NepalDistrictDirectory.byId('kaski')!;
    await tester.pumpWidget(
      MaterialApp(
        home: DistrictDetailScreen(
          district: district,
          watchDistrict: () => Stream.value(
            DistrictModel(
              id: 'kaski',
              name: 'Kaski',
              province: 'Gandaki',
              description: 'A district.',
              experienceTypes: const ['Nature'],
              lessExplored: true,
            ),
          ),
          watchPlaces: () => Stream.value(const []),
          watchVisited: () => Stream.value(const <String>{}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(lessExploredLabelText), findsOneWidget);
    await tester.tap(find.byTooltip('About less-explored label'));
    await tester.pumpAndSettle();
    expect(find.text(lessExploredInfoNote), findsOneWidget);
  });

  for (final size in [const Size(320, 568), const Size(1024, 768)]) {
    testWidgets('district and place ticket sheets open and return at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final district = NepalDistrictDirectory.byId('kaski')!;
      await tester.pumpWidget(
        MaterialApp(
          home: DistrictDetailScreen(
            district: district,
            watchDistrict: () => Stream.value(
              DistrictModel.fromMap(district.id, {'name': district.name}),
            ),
            watchPlaces: () => Stream.value([
              PlaceModel.fromMap('kaski--sarangkot', {
                'districtId': district.id,
                'name': 'Sarangkot',
              }),
            ]),
            watchVisited: () => Stream.value(const {}),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final actions = find.text('Tickets and permits');
      expect(actions, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        await tester.ensureVisible(actions.at(i));
        await tester.tap(actions.at(i));
        await tester.pumpAndSettle();
        final sheet = find.byType(BottomSheet);
        expect(
          find.descendant(
            of: sheet,
            matching: find.text('Information Unavailable'),
          ),
          findsNWidgets(2),
        );
        if (i == 0) {
          await tester.tap(find.byTooltip('Close'));
        } else {
          await tester.binding.handlePopRoute();
        }
        await tester.pumpAndSettle();
        expect(sheet, findsNothing);
        expect(find.text('Sarangkot'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('district page stays scrollable on a compact keyboard layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final district = NepalDistrictDirectory.byId('kaski')!;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            textScaler: TextScaler.linear(1.5),
            viewInsets: EdgeInsets.only(bottom: 300),
          ),
          child: DistrictDetailScreen(
            district: district,
            watchDistrict: () => Stream.value(
              DistrictModel(
                id: 'kaski',
                name: 'Kaski',
                province: 'Gandaki',
                description: 'A long district description. ' * 12,
                experienceTypes: const ['Nature', 'Adventure'],
                travelDetails: const {
                  'bestSeason': 'Spring and autumn',
                  'transportNotes': 'Road and air transport are available.',
                },
              ),
            ),
            watchPlaces: () => Stream.value(const []),
            watchVisited: () => Stream.value(const {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const Key('district-detail-scroll-view')),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('Places to visit'), 100);
    expect(find.text('Places to visit'), findsOneWidget);
  });
}
