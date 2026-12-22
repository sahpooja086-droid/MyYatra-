import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/main.dart' show AuthGate;
import 'package:myyatra/services/admin_authorization_service.dart';
import 'package:myyatra/widgets/myyatra_logo.dart';
import 'package:myyatra/widgets/startup_splash.dart';

void main() {
  testWidgets('one splash spans session and role checks without a timer', (
    tester,
  ) async {
    final sessions = StreamController<bool>();
    addTearDown(sessions.close);
    final checker = _PendingRole();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          signedInChanges: sessions.stream,
          authorizationChecker: checker,
        ),
      ),
    );
    final splash = find.byType(StartupSplash);
    final element = tester.element(splash);
    sessions.add(true);
    await tester.pump();
    await tester.pump();
    expect(tester.element(splash), same(element));
    expect(find.text('Your Travel Journey'), findsNothing);
    checker.role.complete(false);
    await tester.pump();
    await tester.pump();
    expect(splash, findsNothing);
    expect(find.text('Your Travel Journey'), findsOneWidget);
    await tester.pumpAndSettle();

    checker.role = Completer<bool>();
    sessions.add(true);
    await tester.pump();
    await tester.pump();
    expect(find.text('Your Travel Journey'), findsNothing);
    expect(splash, findsNothing);
    sessions.add(false);
    await tester.pumpAndSettle();
    checker.role.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('Namaste, Explorer!'), findsOneWidget);
    expect(find.text('Admin Dashboard'), findsNothing);
  });

  testWidgets('reduced motion opens login as soon as sign-out resolves', (
    tester,
  ) async {
    final sessions = StreamController<bool>();
    addTearDown(sessions.close);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: AuthGate(signedInChanges: sessions.stream),
        ),
      ),
    );
    expect(find.byType(StartupSplash), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    sessions.add(false);
    await tester.pump();
    await tester.pump();
    expect(find.byType(StartupSplash), findsNothing);
    expect(find.text('Namaste, Explorer!'), findsOneWidget);
    final fade = find.ancestor(
      of: find.text('Namaste, Explorer!'),
      matching: find.byType(Opacity),
    );
    expect(tester.widget<Opacity>(fade.first).opacity, 1);
  });

  test('native splash uses the complete, unmodified brand asset', () {
    expect(
      File('android/app/src/main/res/drawable-nodpi/myyatra_launch_mark.png')
          .readAsBytesSync(),
      File('assets/images/myyatra_logo.png').readAsBytesSync(),
    );
  });

  for (final size in [
    const Size(320, 568),
    const Size(412, 900),
    const Size(844, 390),
    const Size(1024, 1366),
  ]) {
    testWidgets('splash preserves logo proportions and scrolls at $size', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 3;
      tester.view.physicalSize = size * 3;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              devicePixelRatio: 3,
              disableAnimations: true,
              textScaler: TextScaler.linear(2),
            ),
            child: const StartupSplash(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mark = tester.getSize(find.byType(MyYatraLogo));
      expect(mark.width * 3, lessThanOrEqualTo(72));
      expect(mark.aspectRatio, closeTo(72 / 67, .001));
      expect(find.text(MyYatraLogo.tagline), findsOneWidget);
      expect(find.text('Your journey. Your Nepal.'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final status = find.text('Preparing your journey...');
      await tester.ensureVisible(status);
      expect(
        tester.getRect(status).bottom,
        lessThanOrEqualTo(size.height + .01),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('startup animation can be interrupted immediately by readiness', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: StartupPresentation(destination: null)),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final mark = find.byType(MyYatraLogo);
    final initialWidth = tester.getRect(mark).width;
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getRect(mark).width, greaterThan(initialWidth));
    await tester.pumpWidget(
      const MaterialApp(home: StartupPresentation(destination: Text('Ready'))),
    );
    expect(find.byType(StartupSplash), findsNothing);
    expect(find.text('Ready'), findsOneWidget);
    await tester.pumpAndSettle();
  });
}

class _PendingRole implements AdminAuthorizationChecker {
  var role = Completer<bool>();

  @override
  Future<bool> isCurrentUserAdmin({bool forceRefresh = false}) => role.future;
}
