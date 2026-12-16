import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/nepal_district_directory.dart';
import 'package:myyatra/models/province_progress_model.dart';
import 'package:myyatra/models/visit_model.dart';
import 'package:myyatra/screens/regional/regional_progress_screen.dart';
import 'package:myyatra/services/regional_progress_service.dart';

VisitModel _visit(String districtId, {String? districtName}) => VisitModel(
  id: 'visit-$districtId',
  districtId: districtId,
  districtName: districtName,
);

void main() {
  test('calculates province progress with unique canonical districts', () {
    final progress = RegionalProgressService.calculate([
      _visit('kaski'),
      _visit('kaski'),
      _visit('Kathmandu', districtName: 'Kathmandu'),
      _visit('ilam'),
      _visit('not-a-district'),
    ]);
    expect(progress, hasLength(7));
    final gandaki = progress.firstWhere((p) => p.province == 'Gandaki');
    expect(gandaki.totalCount, 11);
    expect(gandaki.visitedCount, 1);
    expect(gandaki.level, ProvinceProgressLevel.inProgress);
    final bagmati = progress.firstWhere((p) => p.province == 'Bagmati');
    expect(bagmati.visitedCount, 1);
    final koshi = progress.firstWhere((p) => p.province == 'Koshi');
    expect(koshi.totalCount, 14);
    expect(koshi.visitedCount, 1);
    final karnali = progress.firstWhere((p) => p.province == 'Karnali');
    expect(karnali.visitedCount, 0);
    expect(karnali.level, ProvinceProgressLevel.notStarted);
  });

  test('classifies progress levels by percentage', () {
    final districts = NepalDistrictDirectory.districts
        .where((d) => d.province == 'Bagmati')
        .toList();
    final allZero = RegionalProgressService.calculate(const []);
    expect(allZero.first.level, ProvinceProgressLevel.notStarted);
    final half = RegionalProgressService.calculate([
      for (final d in districts.take(7)) _visit(d.id),
    ]);
    expect(
      half.firstWhere((p) => p.province == 'Bagmati').level,
      ProvinceProgressLevel.wellExplored,
    );
  });

  testWidgets('shows provinces and reacts to live visit changes', (
    tester,
  ) async {
    final controller = StreamController<List<VisitModel>>.broadcast();
    addTearDown(controller.close);
    await tester.pumpWidget(
      MaterialApp(
        home: RegionalProgressScreen(
          service: RegionalProgressService(
            watchVisits: () => controller.stream,
          ),
        ),
      ),
    );
    controller.add(const []);
    await tester.pumpAndSettle();
    for (final province in NepalDistrictDirectory.provinces) {
      expect(find.byKey(ValueKey('province-card-$province')), findsOneWidget);
    }
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('province-card-Karnali')),
        matching: find.text('Not started'),
      ),
      findsOneWidget,
    );

    controller.add([_visit('ilam')]);
    await tester.pumpAndSettle();
    expect(find.text('1/14 districts visited'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('province-card-Koshi')),
        matching: find.text('In progress'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('province-card-Karnali')),
        matching: find.text('Not started'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('province details lists only unvisited districts', (
    tester,
  ) async {
    final visits = [_visit('ilam')];
    await tester.pumpWidget(
      MaterialApp(
        home: RegionalProgressScreen(
          service: RegionalProgressService(
            watchVisits: () => Stream.value(visits),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Koshi'));
    await tester.pumpAndSettle();
    expect(find.text('Unvisited districts (13)'), findsOneWidget);
    expect(find.byKey(const ValueKey('unvisited-ilam')), findsNothing);
    expect(find.byKey(const ValueKey('unvisited-bhojpur')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('visited-ilam')),
      200,
    );
    expect(find.byKey(const ValueKey('visited-ilam')), findsOneWidget);
  });

  testWidgets('shows congratulations when every district is visited', (
    tester,
  ) async {
    final visits = [
      for (final district in NepalDistrictDirectory.districts)
        if (district.province == 'Madhesh') _visit(district.id),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: RegionalProgressScreen(
          service: RegionalProgressService(
            watchVisits: () => Stream.value(visits),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('8/8 districts visited'), findsOneWidget);
    await tester.tap(find.text('Madhesh'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Congratulations! You have visited all districts in this province!',
      ),
      findsOneWidget,
    );
    expect(find.text('Unvisited districts (0)'), findsOneWidget);
  });

  testWidgets('shows error state with retry', (tester) async {
    var attempts = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: RegionalProgressScreen(
          service: RegionalProgressService(
            watchVisits: () => ++attempts == 1
                ? Stream.error(StateError('offline'))
                : Stream.value(const <VisitModel>[]),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('offline'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Across all 7 provinces'), findsOneWidget);
  });
}
