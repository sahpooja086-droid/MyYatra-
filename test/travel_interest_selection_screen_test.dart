import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/screens/settings/settings_screen.dart';
import 'package:myyatra/screens/settings/travel_interest_selection_screen.dart';
import 'package:myyatra/services/travel_interest_service.dart';

class _FakeTravelInterestService implements TravelInterestService {
  _FakeTravelInterestService({
    this.initial = const [],
    this.loadError,
    this.saveError,
    this.loadCompleter,
    this.saveCompleter,
  });

  final List<String> initial;
  final Object? loadError;
  final Object? saveError;
  final Completer<List<String>>? loadCompleter;
  final Completer<void>? saveCompleter;
  int loadCalls = 0;
  int saveCalls = 0;
  List<String>? saved;

  @override
  Future<List<String>> loadInterests() async {
    loadCalls++;
    if (loadCompleter != null) return loadCompleter!.future;
    if (loadError != null) throw loadError!;
    return initial;
  }

  @override
  Future<void> saveInterests(Iterable<String> interests) async {
    saveCalls++;
    if (saveCompleter != null) await saveCompleter!.future;
    if (saveError != null) throw saveError!;
    saved = interests.toList(growable: false);
  }
}

class _SettingsHost extends StatelessWidget {
  const _SettingsHost({required this.service});

  final TravelInterestService service;

  @override
  Widget build(BuildContext context) =>
      SettingsScreen(travelInterests: service);
}

Future<void> _pump(
  WidgetTester tester,
  TravelInterestService service, {
  bool useSettings = false,
}) async {
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: useSettings
          ? _SettingsHost(service: service)
          : _RouteHost(service: service),
    ),
  );
  await tester.pumpAndSettle();
  if (useSettings) {
    await tester.tap(find.text('Travel interests'));
    await tester.pumpAndSettle();
  } else {
    await tester.tap(find.text('Open travel interests'));
    await tester.pumpAndSettle();
  }
}

class _RouteHost extends StatelessWidget {
  const _RouteHost({required this.service});

  final TravelInterestService service;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: TextButton(
        onPressed: () => Navigator.of(context).push<bool>(
          MaterialPageRoute<bool>(
            builder: (_) => TravelInterestSelectionScreen(service: service),
          ),
        ),
        child: const Text('Open travel interests'),
      ),
    ),
  );
}

Finder _chip(String interest) =>
    find.byKey(ValueKey('travel-interest-$interest'));

Future<void> _toggle(WidgetTester tester, String interest) async {
  final finder = _chip(interest);
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pump();
}

void main() {
  testWidgets('settings exposes the interest selector to signed-in users', (
    tester,
  ) async {
    final service = _FakeTravelInterestService();
    await _pump(tester, service, useSettings: true);

    expect(find.text('Choose your travel interests'), findsOneWidget);
    expect(service.loadCalls, 1);
  });

  testWidgets(
    'shows all six categories and supports selecting and deselecting',
    (tester) async {
      await _pump(tester, _FakeTravelInterestService());

      expect(
        find.text(
          'Select all the experiences that interest you. You can change them anytime.',
        ),
        findsOneWidget,
      );
      expect(find.byType(FilterChip), findsNWidgets(6));
      for (final interest in travelInterestCategories) {
        expect(_chip(interest), findsOneWidget);
        expect(tester.widget<FilterChip>(_chip(interest)).selected, isFalse);
      }

      await _toggle(tester, 'Nature');
      await _toggle(tester, 'Food');
      expect(tester.widget<FilterChip>(_chip('Nature')).selected, isTrue);
      expect(tester.widget<FilterChip>(_chip('Food')).selected, isTrue);
      await _toggle(tester, 'Nature');
      expect(tester.widget<FilterChip>(_chip('Nature')).selected, isFalse);
      expect(tester.widget<FilterChip>(_chip('Food')).selected, isTrue);
    },
  );

  testWidgets('empty selection shows validation and stays on the screen', (
    tester,
  ) async {
    final service = _FakeTravelInterestService();
    await _pump(tester, service);

    await tester.tap(find.text('Continue'));
    await tester.pump();

    expect(
      find.text('Please select at least one travel interest to continue.'),
      findsOneWidget,
    );
    expect(find.text('Open travel interests'), findsNothing);
    expect(service.saveCalls, 0);
  });

  testWidgets(
    'loads saved interests, replaces them, and returns after saving',
    (tester) async {
      final service = _FakeTravelInterestService(
        initial: const ['Nature', 'Culture'],
      );
      await _pump(tester, service);

      expect(tester.widget<FilterChip>(_chip('Nature')).selected, isTrue);
      expect(tester.widget<FilterChip>(_chip('Culture')).selected, isTrue);
      expect(tester.widget<FilterChip>(_chip('Food')).selected, isFalse);
      await _toggle(tester, 'Nature');
      await _toggle(tester, 'Food');
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(service.saved, ['Culture', 'Food']);
      expect(find.text('Open travel interests'), findsOneWidget);
    },
  );

  testWidgets('missing saved interests start with an empty selection', (
    tester,
  ) async {
    await _pump(tester, _FakeTravelInterestService(initial: const []));

    expect(find.text('0 selected'), findsOneWidget);
    for (final interest in travelInterestCategories) {
      expect(tester.widget<FilterChip>(_chip(interest)).selected, isFalse);
    }
  });

  testWidgets('loading state disables interaction until saved values arrive', (
    tester,
  ) async {
    final completer = Completer<List<String>>();
    final service = _FakeTravelInterestService(loadCompleter: completer);
    await tester.pumpWidget(MaterialApp(home: _RouteHost(service: service)));
    await tester.tap(find.text('Open travel interests'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    completer.complete(const ['Adventure']);
    await tester.pumpAndSettle();
    expect(tester.widget<FilterChip>(_chip('Adventure')).selected, isTrue);
  });

  testWidgets('load and save errors are shown without leaving the screen', (
    tester,
  ) async {
    final service = _FakeTravelInterestService(
      loadError: Exception('Load failed'),
    );
    await _pump(tester, service);
    expect(
      find.text(
        'Travel interests could not be loaded. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(service.loadCalls, 2);
  });

  testWidgets('prevents a second Continue while saving', (tester) async {
    final saveCompleter = Completer<void>();
    final service = _FakeTravelInterestService(saveCompleter: saveCompleter);
    await _pump(tester, service);
    await _toggle(tester, 'Nature');

    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(service.saveCalls, 1);
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );
    saveCompleter.complete();
    await tester.pumpAndSettle();
    expect(find.text('Open travel interests'), findsOneWidget);
  });

  testWidgets('saving errors keep the selection screen open', (tester) async {
    final service = _FakeTravelInterestService(
      saveError: Exception('Save failed'),
    );
    await _pump(tester, service);
    await _toggle(tester, 'Historical');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(find.textContaining('could not be saved'), findsOneWidget);
    expect(find.text('Choose your travel interests'), findsOneWidget);
  });
}
