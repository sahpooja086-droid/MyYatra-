import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_boundaries.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/district_model.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/screens/districts/district_detail_screen.dart';
import 'package:myyatra/screens/districts/district_map_screen.dart';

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
      expect(find.text('Festival in October'), findsOneWidget);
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
}
