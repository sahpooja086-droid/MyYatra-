import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/screens/auth/idle_timeout_gate.dart';
import 'package:myyatra/screens/dashboard/dashboard_screen.dart';

void main() {
  group('IdleTimeoutGate', () {
    Widget gate(VoidCallback onTimeout) {
      return MaterialApp(
        home: IdleTimeoutGate(
          timeout: const Duration(seconds: 10),
          onTimeout: onTimeout,
          child: const Scaffold(body: Text('content')),
        ),
      );
    }

    testWidgets('calls onTimeout once after the idle time has passed', (
      tester,
    ) async {
      var timeouts = 0;
      await tester.pumpWidget(gate(() => timeouts++));

      await tester.pump(const Duration(seconds: 9));
      expect(timeouts, 0);

      await tester.pump(const Duration(seconds: 2));
      expect(timeouts, 1);

      await tester.pump(const Duration(seconds: 30));
      expect(timeouts, 1);
    });

    testWidgets('a touch restarts the countdown', (tester) async {
      var timeouts = 0;
      await tester.pumpWidget(gate(() => timeouts++));

      await tester.pump(const Duration(seconds: 8));
      await tester.tapAt(const Offset(100, 100));
      await tester.pump(const Duration(seconds: 8));
      expect(timeouts, 0);

      await tester.pump(const Duration(seconds: 3));
      expect(timeouts, 1);
    });
  });

  testWidgets('opens account to sign out and keeps the email off Home', (
    tester,
  ) async {
    var signedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          authDisplayName: 'traveler@example.com',
          onSignOut: () => signedOut = true,
        ),
      ),
    );
    expect(find.text('Your Travel Journey'), findsOneWidget);
    expect(find.text('Namaste, Traveller,'), findsOneWidget);
    expect(find.text('traveler@example.com'), findsNothing);
    expect(find.text('Sign out'), findsNothing);
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Sign out'));
    await tester.tap(find.text('Sign out'));
    expect(signedOut, isTrue);
  });
}
