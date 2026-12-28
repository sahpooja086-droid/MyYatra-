import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/main.dart';
import 'package:myyatra/screens/admin/admin_authorization_screen.dart';
import 'package:myyatra/screens/auth/forgot_password_screen.dart';
import 'package:myyatra/screens/auth/login_screen.dart';
import 'package:myyatra/screens/auth/register_screen.dart';
import 'package:myyatra/widgets/myyatra_logo.dart';

void main() {
  test('cloud opt-in requires Android debug and rejects emulator flags', () {
    expect(cloudDebugConfigurationError(isAndroidDebug: true), isNull);
    expect(
      cloudDebugConfigurationError(isAndroidDebug: false),
      contains('only in Android debug'),
    );
    expect(
      cloudDebugConfigurationError(
        isAndroidDebug: true,
        districtEmulator: true,
      ),
      contains('cannot be combined'),
    );
    expect(
      cloudDebugConfigurationError(isAndroidDebug: true, placeEmulator: true),
      contains('cannot be combined'),
    );
    expect(
      cloudDebugConfigurationError(
        isAndroidDebug: true,
        emulatorHostSpecified: true,
      ),
      contains('cannot be combined'),
    );
  });

  test('Android maps host loopback to the emulator bridge', () {
    expect(
      emulatorHostForPlatform('127.0.0.1', TargetPlatform.android),
      '10.0.2.2',
    );
    expect(
      emulatorHostForPlatform('10.0.2.2', TargetPlatform.android),
      '10.0.2.2',
    );
    expect(
      emulatorHostForPlatform('localhost', TargetPlatform.windows),
      'localhost',
    );
  });

  testWidgets(
    'sign-in, logout, and signing in again use the injected token claims',
    (tester) async {
      final auth = _SessionAuth();
      addTearDown(auth.events.close);
      await tester.pumpWidget(
        MaterialApp(
          home: AuthGate(
            firebaseAuth: auth,
            districtsStream: const Stream.empty(),
          ),
        ),
      );
      auth.events.add(null);
      await tester.pumpAndSettle();

      await _submitLogin(tester, 'admin@myyatra.test');
      expect(find.text('Admin Dashboard'), findsOneWidget);
      await tester.tap(find.byTooltip('Log out'));
      await tester.pumpAndSettle();
      expect(find.text('Namaste, Explorer!'), findsOneWidget);

      await _submitLogin(tester, 'traveler@myyatra.test');
      expect(find.text('Your Nepal Story'), findsOneWidget);
      expect(find.text('Manage Districts'), findsNothing);
      await tester.tap(find.text('Profile'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Refresh authorization'));
      await tester.tap(find.text('Refresh authorization'));
      await tester.pumpAndSettle();
      expect(auth.currentUser!.refreshed, isTrue);
      expect(find.text('Manage Districts'), findsNothing);
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      expect(find.text('Your Nepal Story'), findsOneWidget);
    },
  );

  for (final (code, message) in [
    (
      'invalid-credential',
      'Local sign-in failed. Check the email and password, and confirm your saved demo accounts were imported.',
    ),
    (
      'wrong-password',
      'Local sign-in failed. Check the email and password, and confirm your saved demo accounts were imported.',
    ),
    (
      'user-not-found',
      'This account is missing from the local Auth Emulator. Start it with your saved demo data and try again.',
    ),
    (
      'network-request-failed',
      'Could not reach the local Auth Emulator. Start the demo emulators and try again.',
    ),
  ]) {
    testWidgets('local sign-in explains $code safely', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(
            auth: _RecordingAuth(code: code),
            useEmulator: true,
          ),
        ),
      );
      await _submitLogin(tester, 'traveler@myyatra.test');
      expect(find.text(message), findsOneWidget);
    });
  }

  testWidgets('all signed-out views retain the complete original logo', (
    tester,
  ) async {
    void expectLogo() {
      final logo = find.byType(MyYatraLogo);
      final image = tester.widget<Image>(
        find.descendant(of: logo, matching: find.byType(Image)),
      );
      expect(
        (image.image as AssetImage).assetName,
        'assets/images/myyatra_logo.png',
      );
      expect(image.fit, BoxFit.contain);
      expect(image.color, isNull);
      expect(
        find.ancestor(of: logo, matching: find.byType(ClipOval)),
        findsNothing,
      );
    }

    for (final screen in [
      const LoginScreen(),
      const RegisterScreen(),
      AdminLoginScreen(signIn: (_, _) async {}, onBack: () {}),
      ForgotPasswordScreen(
        initialEmail: 'test@example.test',
        sendPasswordResetEmail: (_) async {},
      ),
    ]) {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pumpAndSettle();
      expectLogo();
    }
    final send = find.text('Send Reset Link');
    await tester.ensureVisible(send);
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('Check your inbox'), findsOneWidget);
    expectLogo();
  });

  for (final size in [
    const Size(320, 568),
    const Size(390, 844),
    const Size(430, 932),
    const Size(1024, 1366),
  ]) {
    testWidgets('auth forms scroll above the keyboard at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);
      for (final (screen, action) in <(Widget, String)>[
        (const LoginScreen(), 'Continue My Yatra'),
        (const RegisterScreen(), 'Create My Account'),
        (const ForgotPasswordScreen(), 'Send Reset Link'),
        (
          AdminLoginScreen(signIn: (_, _) async {}, onBack: () {}),
          'Sign In as Administrator',
        ),
      ]) {
        tester.view.resetViewInsets();
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery.withClampedTextScaling(
              minScaleFactor: 1.6,
              maxScaleFactor: 1.6,
              child: screen,
            ),
          ),
        );
        await tester.pumpAndSettle();
        final last = find.byType(TextFormField).last;
        await tester.ensureVisible(last);
        await tester.showKeyboard(last);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await tester.pumpAndSettle();
        await tester.ensureVisible(last);
        await tester.pumpAndSettle();
        expect(last.hitTestable(), findsOneWidget);
        final submit = find.text(action);
        await tester.ensureVisible(submit);
        await tester.pumpAndSettle();
        expect(submit.hitTestable(), findsOneWidget);
        await tester.tap(submit);
        await tester.pumpAndSettle();
        expect(tester.state<FormFieldState<String>>(last).hasError, isTrue);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('registration validates confirmation and returns to login', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    Future<void> tap(String text) async {
      final target = find.text(text);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap('Join MyYatra');
    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(4));
    await tester.enterText(fields.at(2), 'password1');
    await tester.enterText(fields.last, 'password2');
    await tap('Create My Account');
    expect(find.text('Passwords do not match'), findsOneWidget);
    await tap('Privacy Policy & Terms');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap('Close');
    await tap('Sign in');
    expect(find.text('Namaste, Explorer!'), findsOneWidget);
  });

  testWidgets(
    'admin submission disables duplicate taps and recovers from network errors',
    (tester) async {
      final pending = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AdminLoginScreen(
            signIn: (_, _) {
              calls++;
              return pending.future;
            },
            onBack: () {},
          ),
        ),
      );
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'admin@example.test');
      await tester.enterText(fields.last, 'test input');
      final button = find.byType(ElevatedButton);
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNull);
      pending.completeError(
        FirebaseAuthException(code: 'network-request-failed'),
      );
      await tester.pumpAndSettle();
      expect(calls, 1);
      expect(find.text('Check your connection and try again.'), findsOneWidget);
      expect(tester.widget<ElevatedButton>(button).onPressed, isNotNull);
    },
  );

  group('LoginScreen', () {
    testWidgets('password is hidden by default and the eye icon toggles it', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      TextField passwordField() {
        return tester.widget<TextField>(find.byType(TextField).at(1));
      }

      expect(passwordField().obscureText, isTrue);
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

      await tester.ensureVisible(find.byTooltip('Show password'));
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();

      expect(passwordField().obscureText, isFalse);
      expect(find.byIcon(Icons.visibility_off_outlined), findsOneWidget);
      expect(find.byTooltip('Hide password'), findsOneWidget);

      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();

      expect(passwordField().obscureText, isTrue);
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    });

    testWidgets('shows validation messages for empty fields', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.ensureVisible(find.text('Continue My Yatra'));
      await tester.tap(find.text('Continue My Yatra'));
      await tester.pump();

      final fields = find.byType(TextFormField);
      expect(
        tester.state<FormFieldState<String>>(fields.first).errorText,
        'Enter a valid email address',
      );
      expect(
        tester.state<FormFieldState<String>>(fields.last).errorText,
        'Enter your password',
      );
    });

    testWidgets('Forgot password link opens the recovery screen', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();

      expect(find.text('Find Your Way Back.'), findsOneWidget);
      expect(find.text('Send Reset Link'), findsOneWidget);
    });

    testWidgets('Join MyYatra link opens the registration screen', (
      tester,
    ) async {
      final auth = _RecordingAuth();
      var registrationCompleted = false;
      await tester.pumpWidget(
        MaterialApp(
          home: LoginScreen(
            auth: auth,
            useEmulator: true,
            onRegistrationComplete: () => registrationCompleted = true,
          ),
        ),
      );

      expect(find.text('Join MyYatra'), findsOneWidget);
      await tester.ensureVisible(find.text('Join MyYatra'));
      await tester.tap(find.text('Join MyYatra'));
      await tester.pumpAndSettle();

      expect(find.byType(RegisterScreen), findsOneWidget);
      expect(
        tester.widget<RegisterScreen>(find.byType(RegisterScreen)).auth,
        same(auth),
      );
      final registerScreen = tester.widget<RegisterScreen>(
        find.byType(RegisterScreen),
      );
      registerScreen.onRegistrationComplete?.call();
      expect(registrationCompleted, isTrue);
      expect(
        find.text('Every great journey begins with a single step.'),
        findsOneWidget,
      );
    });

    testWidgets('sign-in and password reset use the injected Firebase Auth', (
      tester,
    ) async {
      final auth = _RecordingAuth();
      await tester.pumpWidget(MaterialApp(home: LoginScreen(auth: auth)));
      await tester.enterText(
        find.byType(TextFormField).first,
        ' user@example.com ',
      );
      await tester.enterText(find.byType(TextFormField).last, 'test input');
      await tester.ensureVisible(find.text('Continue My Yatra'));
      await tester.tap(find.text('Continue My Yatra'));
      await tester.pumpAndSettle();
      expect(auth.signedInEmail, 'user@example.com');

      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Send Reset Link'));
      await tester.tap(find.text('Send Reset Link'));
      await tester.pumpAndSettle();
      expect(auth.resetEmail, 'user@example.com');
      expect(find.text('Check your inbox'), findsOneWidget);
    });
  });

  group('ForgotPasswordScreen', () {
    testWidgets('pre-fills the email passed from the login screen', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            initialEmail: 'user@example.com',
            sendPasswordResetEmail: (_) async {},
          ),
        ),
      );

      expect(find.text('user@example.com'), findsOneWidget);
    });

    testWidgets('rejects an invalid email without contacting Firebase', (
      tester,
    ) async {
      final sentTo = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            sendPasswordResetEmail: (email) async => sentTo.add(email),
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), 'not-an-email');
      await tester.ensureVisible(find.text('Send Reset Link'));
      await tester.tap(find.text('Send Reset Link'));
      await tester.pump();

      expect(find.text('Enter a valid email address'), findsOneWidget);
      expect(sentTo, isEmpty);
    });

    testWidgets('sends the reset email and shows the success message', (
      tester,
    ) async {
      final sentTo = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            sendPasswordResetEmail: (email) async => sentTo.add(email),
          ),
        ),
      );

      await tester.enterText(find.byType(TextFormField), '  user@example.com ');
      await tester.ensureVisible(find.text('Send Reset Link'));
      await tester.tap(find.text('Send Reset Link'));
      await tester.pumpAndSettle();

      expect(sentTo, ['user@example.com']);
      expect(find.text('Check your inbox'), findsOneWidget);
      expect(find.textContaining('user@example.com'), findsOneWidget);
    });

    testWidgets('shows a friendly message when no account is found', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            initialEmail: 'nobody@example.com',
            sendPasswordResetEmail: (_) async {
              throw FirebaseAuthException(code: 'user-not-found');
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text('Send Reset Link'));
      await tester.tap(find.text('Send Reset Link'));
      await tester.pumpAndSettle();

      expect(
        find.text('No account was found with that email address.'),
        findsOneWidget,
      );
      expect(find.text('Check your inbox'), findsNothing);
    });

    testWidgets('shows a connection message when the network fails', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            initialEmail: 'user@example.com',
            sendPasswordResetEmail: (_) async {
              throw FirebaseAuthException(code: 'network-request-failed');
            },
          ),
        ),
      );

      await tester.ensureVisible(find.text('Send Reset Link'));
      await tester.tap(find.text('Send Reset Link'));
      await tester.pumpAndSettle();

      expect(
        find.text('Connection problem. Check your internet and try again.'),
        findsOneWidget,
      );
    });

    testWidgets('"Use a different email" returns to the form', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ForgotPasswordScreen(
            initialEmail: 'user@example.com',
            sendPasswordResetEmail: (_) async {},
          ),
        ),
      );

      await tester.ensureVisible(find.text('Send Reset Link'));
      await tester.tap(find.text('Send Reset Link'));
      await tester.pumpAndSettle();
      expect(find.text('Check your inbox'), findsOneWidget);

      await tester.ensureVisible(find.text('Use a different email'));
      await tester.tap(find.text('Use a different email'));
      await tester.pumpAndSettle();

      expect(find.text('Send Reset Link'), findsOneWidget);
      expect(find.text('Check your inbox'), findsNothing);
    });
  });
}

class _RecordingAuth extends Fake implements FirebaseAuth {
  _RecordingAuth({this.code = 'invalid-credential'});

  final String code;
  String? signedInEmail;
  String? resetEmail;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    signedInEmail = email;
    throw FirebaseAuthException(code: code);
  }

  @override
  Future<void> sendPasswordResetEmail({
    required String email,
    ActionCodeSettings? actionCodeSettings,
  }) async {
    resetEmail = email;
  }
}

Future<void> _submitLogin(WidgetTester tester, String email) async {
  final fields = find.byType(TextFormField);
  await tester.ensureVisible(fields.first);
  await tester.enterText(fields.first, email);
  await tester.ensureVisible(fields.last);
  await tester.enterText(fields.last, 'test input');
  final submit = find.text('Continue My Yatra');
  await tester.ensureVisible(submit);
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

class _SessionAuth extends Fake implements FirebaseAuth {
  final events = StreamController<User?>.broadcast();
  _ClaimUser? _user;

  @override
  _ClaimUser? get currentUser => _user;

  @override
  Stream<User?> idTokenChanges() => events.stream;

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) async {
    _user = _ClaimUser(email);
    events.add(_user);
    return _TestCredential();
  }

  @override
  Future<void> signOut() async {
    _user = null;
    events.add(null);
  }
}

class _ClaimUser extends Fake implements User {
  _ClaimUser(this.email);

  @override
  final String email;
  @override
  String get uid => email;
  @override
  String? get displayName => null;
  @override
  String? get photoURL => null;

  bool refreshed = false;

  @override
  Future<IdTokenResult> getIdTokenResult([bool forceRefresh = false]) async {
    refreshed |= forceRefresh;
    return _ClaimToken(email.startsWith('admin@'));
  }
}

class _ClaimToken extends Fake implements IdTokenResult {
  _ClaimToken(this.admin);

  final bool admin;

  @override
  Map<String, dynamic> get claims => {'admin': admin};
}

class _TestCredential extends Fake implements UserCredential {}
