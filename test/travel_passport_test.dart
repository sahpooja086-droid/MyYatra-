import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/models/journey_dna.dart';
import 'package:myyatra/screens/dashboard/dashboard_screen.dart';
import 'package:myyatra/screens/dashboard/dashboard_sections.dart';
import 'package:myyatra/screens/dashboard/travel_passport.dart';

Future<void> tapLabel(WidgetTester tester, String label) async {
  final target = find.text(label);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Profile tab displays live passport data and keeps Home intact', (
    tester,
  ) async {
    final names = StreamController<String?>();
    final visits = StreamController<Set<String>>();
    addTearDown(names.close);
    addTearDown(visits.close);
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          authDisplayName: 'Nima Sherpa',
          watchProfileName: () => names.stream,
          watchVisited: () => visits.stream,
          journeyDnaPreferences: const JourneyDnaPreferences(
            interests: {'Nature'},
          ),
          onSignOut: () {},
        ),
      ),
    );
    expect(find.text('Your Nepal Story'), findsOneWidget);
    // Inspect the waiting state before delivering the first stream event.
    await tester.tap(find.text('Profile'));
    await tester.pump();
    expect(
      tester
          .widget<DashboardNavigation>(find.byType(DashboardNavigation))
          .selected,
      4,
    );
    expect(find.byType(TravelPassport), findsOneWidget);
    expect(find.text('My Travel Passport'), findsOneWidget);
    expect(find.text('Profile & Account'), findsNothing);
    expect(find.text('NS'), findsOneWidget);
    expect(find.text('Loading districts...'), findsOneWidget);
    names.add('Maya Karki');
    visits.add({'kaski', 'mustang', 'not-a-district'});
    await tester.pumpAndSettle();
    expect(find.text('Maya Karki'), findsOneWidget);
    expect(find.text('MK'), findsOneWidget);
    expect(find.text('Nature Explorer'), findsOneWidget);
    expect(find.text('2 / 77 districts visited'), findsOneWidget);
    visits.add({});
    await tester.pumpAndSettle();
    expect(find.text('0 / 77 districts visited'), findsOneWidget);
    await tapLabel(tester, 'Home');
    expect(find.text('Namaste, Maya Karki.'), findsOneWidget);
    expect(find.byType(TravelPassport), findsNothing);
  });

  testWidgets('Travel and account shortcuts open the existing screens', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          onSignOut: () {},
          watchStoredDnaScores: () => Stream.value(null),
          watchVisited: () => Stream.value({'kaski'}),
        ),
      ),
    );
    await tapLabel(tester, 'Profile');
    for (final (label, destination) in [
      ('Travel History', 'My Journey'),
      ('Favourites', 'Saved Places'),
    ]) {
      await tapLabel(tester, label);
      expect(find.text(destination), findsOneWidget);
      await tapLabel(tester, 'Profile');
    }
    for (final (label, destination) in [
      ('Traveler Type', 'Journey DNA'),
      ('Travel Preferences', 'Preferences'),
      ('Settings', 'Settings'),
      ('Privacy Policy', 'Privacy Policy & Terms'),
    ]) {
      await tapLabel(tester, label);
      if (label != 'Privacy Policy') {
        expect(find.byType(TravelPassport), findsNothing, reason: label);
      }
      expect(find.text(destination), findsWidgets);
      if (label == 'Travel Preferences') {
        expect(find.byTooltip('Edit preferences'), findsOneWidget);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('My Travel Passport'), findsOneWidget);
    }
  });

  for (final width in [320.0, 390.0, 800.0]) {
    testWidgets('Passport scrolls and preserves actions at width $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 620));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final events = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(width == 320 ? 1.6 : 1)),
            child: child!,
          ),
          home: DashboardScreen(
            authDisplayName: 'AnExtremelyLongFirstNameForTesting Family Name',
            onOpenProfile: () => events.add('edit'),
            onVisitedDistrictSetup: () => events.add('setup'),
            onRefreshAuthorization: () => events.add('refresh'),
            onSignOut: () => events.add('sign out'),
          ),
        ),
      );
      await tapLabel(tester, 'Profile');
      expect(find.text('AN'), findsOneWidget);
      expect(find.text('Travel history unavailable'), findsOneWidget);
      for (final label in [
        'Edit Profile',
        'Set Up Visited Districts',
        'Refresh authorization',
        'Sign out',
      ]) {
        await tapLabel(tester, label);
      }
      expect(events, ['edit', 'setup', 'refresh', 'sign out']);
      expect(
        tester.getBottomLeft(find.text('Sign out')).dy,
        lessThan(tester.getTopLeft(find.byType(DashboardNavigation)).dy),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
