import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:myyatra/data/nepal_district_boundaries.dart';
import 'package:myyatra/models/district_visit_model.dart';
import 'package:myyatra/screens/visits/district_map_screen.dart';
import 'package:myyatra/services/district_visits_service.dart';

class _FakeDistrictVisitsService implements DistrictVisitsService {
  _FakeDistrictVisitsService([Map<String, DistrictVisitModel>? initial]) {
    if (initial != null) visits.addAll(initial);
  }

  final Map<String, DistrictVisitModel> visits = {};
  final List<DistrictVisitModel> saved = [];
  final List<String> removed = [];
  final StreamController<Map<String, DistrictVisitModel>> _controller =
      StreamController<Map<String, DistrictVisitModel>>.broadcast();

  @override
  Stream<Map<String, DistrictVisitModel>> watchVisits() async* {
    yield Map<String, DistrictVisitModel>.of(visits);
    yield* _controller.stream;
  }

  @override
  Future<void> saveVisit(DistrictVisitModel visit) async {
    saved.add(visit);
    visits[visit.districtId] = visit;
    _controller.add(Map<String, DistrictVisitModel>.of(visits));
  }

  @override
  Future<void> removeVisit(String districtId) async {
    removed.add(districtId);
    visits.remove(districtId);
    _controller.add(Map<String, DistrictVisitModel>.of(visits));
  }

  Future<void> close() => _controller.close();
}

Future<_FakeDistrictVisitsService> _pumpScreen(
  WidgetTester tester, {
  Map<String, DistrictVisitModel>? initial,
}) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final service = _FakeDistrictVisitsService(initial);
  addTearDown(service.close);

  final boundaries = await tester.runAsync(
    NepalDistrictBoundaries.load,
  );
  expect(boundaries, isNotNull);

  await tester.pumpWidget(
    MaterialApp(
      home: DistrictMapScreen(
        visitsService: service,
        boundaries: boundaries,
      ),
    ),
  );
  for (var i = 0; i < 50; i++) {
    if (find.textContaining('districts visited').evaluate().isNotEmpty) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  return service;
}

Future<void> _openDistrict(
  WidgetTester tester,
  String name,
) async {
  await tester.tap(find.byIcon(Icons.search));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));

  await tester.enterText(find.byType(TextField), name);
  await tester.pump();

  await tester.tap(find.widgetWithText(ListTile, name).first);
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('selecting a district, picking a date and OK saves and shades it',
      (tester) async {
    final service = await _pumpScreen(tester);

    expect(find.text('0 of 77 districts visited'), findsOneWidget);

    await _openDistrict(tester, 'Kathmandu');

    expect(find.byType(CalendarDatePicker), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'OK'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'OK'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(service.saved, hasLength(1));
    expect(service.saved.single.districtId, 'kathmandu');
    expect(service.saved.single.name, 'Kathmandu');
    expect(service.saved.single.visitedAt, isNotNull);
    expect(find.text('1 of 77 districts visited'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.search));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Visited districts (1)'), findsOneWidget);
  });

  testWidgets('cancelling the dialog does not mark the district visited',
      (tester) async {
    final service = await _pumpScreen(tester);

    await _openDistrict(tester, 'Lalitpur');

    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(service.saved, isEmpty);
    expect(find.text('0 of 77 districts visited'), findsOneWidget);
  });

  testWidgets('an already visited district shows its saved date and updates it',
      (tester) async {
    final savedDate = DateTime(2024, 3, 15);
    final service = await _pumpScreen(
      tester,
      initial: {
        'lalitpur': DistrictVisitModel(
          districtId: 'lalitpur',
          name: 'Lalitpur',
          visitedAt: savedDate,
        ),
      },
    );

    expect(find.text('1 of 77 districts visited'), findsOneWidget);

    await _openDistrict(tester, 'Lalitpur');

    expect(find.textContaining('Saved visit date'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'OK'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(service.saved, hasLength(1));
    expect(service.saved.single.districtId, 'lalitpur');
    expect(service.saved.single.visitedAt, isNotNull);
  });
}
