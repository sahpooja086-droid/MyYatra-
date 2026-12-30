import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'theme/app_theme.dart';
import 'theme/appearance.dart';

import 'data/nepal_district_directory.dart';
import 'firebase_options.dart';
import 'models/district_model.dart';
import 'models/place_model.dart';
import 'screens/admin/admin_authorization_screen.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/district_management_screen.dart';
import 'screens/admin/place_management_screen.dart';
import 'screens/auth/idle_timeout_gate.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/districts/district_detail_screen.dart';
import 'screens/districts/district_map_screen.dart';
import 'screens/onboarding/visited_districts_screen.dart';
import 'screens/profile/profile_screen.dart';
import 'services/journey_dna_service.dart';
import 'services/admin_authorization_service.dart';
import 'services/district_mutation_service.dart';
import 'services/district_service.dart';
import 'services/place_service.dart';
import 'services/traveler_district_catalog.dart';
import 'services/visited_district_setup_service.dart';
import 'widgets/startup_splash.dart';

const bool _enableEmulatorDistrictCrud = bool.fromEnvironment(
  'MYYATRA_ENABLE_EMULATOR_DISTRICT_CRUD',
  defaultValue: false,
);
const bool _enableEmulatorPlaceCrud = bool.fromEnvironment(
  'MYYATRA_ENABLE_EMULATOR_PLACE_CRUD',
);
const bool _useCloudFirebase = bool.fromEnvironment(
  'MYYATRA_USE_CLOUD_FIREBASE',
);
const String _firestoreEmulatorHost = String.fromEnvironment(
  'MYYATRA_FIRESTORE_EMULATOR_HOST',
  defaultValue: '10.0.2.2',
);
const String _emulatorProjectId = 'demo-myyatra';
const String _cloudDebugProjectId = 'myyatra-8ebf0';
const _localEmulatorHosts = {'10.0.2.2', '127.0.0.1', 'localhost', '::1'};
const FirebaseOptions _emulatorFirebaseOptions = FirebaseOptions(
  apiKey: 'demo-api-key',
  appId: '1:123456789012:android:0123456789abcdef',
  messagingSenderId: '123456789012',
  projectId: _emulatorProjectId,
  storageBucket: 'demo-myyatra.appspot.com',
);

Future<void> main() async {
  final isAndroidDebug =
      kDebugMode && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  // A normal Android debug run talks to the real Firebase project unless the
  // developer explicitly opts into the local emulators. Requiring a
  // --dart-define used to leave the launcher stuck on a setup screen.
  final useCloudFirebase =
      _useCloudFirebase || (isAndroidDebug && !_enableEmulatorDistrictCrud);

  if (_useCloudFirebase) {
    final error = cloudDebugConfigurationError(
      isAndroidDebug: isAndroidDebug,
      districtEmulator: _enableEmulatorDistrictCrud,
      placeEmulator: _enableEmulatorPlaceCrud,
      emulatorHostSpecified: const bool.hasEnvironment(
        'MYYATRA_FIRESTORE_EMULATOR_HOST',
      ),
    );
    if (error != null) throw StateError(error);
  }
  if (_enableEmulatorPlaceCrud &&
      (!_enableEmulatorDistrictCrud || !kDebugMode)) {
    throw StateError('Place CRUD requires debug Firebase Emulator mode.');
  }
  if (_enableEmulatorDistrictCrud && !kDebugMode) {
    throw StateError(
      'Emulator district CRUD is available only in debug builds.',
    );
  }
  if (_enableEmulatorDistrictCrud &&
      !_localEmulatorHosts.contains(_firestoreEmulatorHost)) {
    throw StateError(
      'District CRUD may connect only to a local Firestore Emulator host.',
    );
  }

  WidgetsFlutterBinding.ensureInitialized();
  await Appearance.instance.load();

  if (kDebugMode &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_enableEmulatorDistrictCrud &&
      !useCloudFirebase) {
    _showEmulatorStartupProblem(
      'Add --dart-define=MYYATRA_ENABLE_EMULATOR_DISTRICT_CRUD=true to the '
      'Android Studio run configuration for local testing, or use '
      '--dart-define=MYYATRA_USE_CLOUD_FIREBASE=true for cloud sign-in. '
      'Then stop and rerun MyYatra.',
    );
    return;
  }

  final emulatorHost = emulatorHostForPlatform(
    _firestoreEmulatorHost,
    defaultTargetPlatform,
  );
  if (_enableEmulatorDistrictCrud) {
    try {
      await _verifyEmulatorsReachable(emulatorHost);
    } on StateError catch (error) {
      _showEmulatorStartupProblem(error.message.toString());
      return;
    }
  }

  FirebaseAuth? firebaseAuth;
  FirebaseStorage? firebaseStorage;
  DistrictService? districtService;
  DistrictMutationService? districtMutationService;
  PlaceService? placeService;
  Future<PlaceService?> Function()? verifiedPlaceMutations;
  VisitedDistrictSetupService? visitedDistrictSetup;
  TravelerDistrictCatalog? travelerDistrictCatalog;
  if (_enableEmulatorDistrictCrud) {
    final firebaseApp = await Firebase.initializeApp(
      name: 'myyatra-demo-emulator',
      options: _emulatorFirebaseOptions,
    );
    if (firebaseApp.options.projectId != _emulatorProjectId) {
      throw StateError('Emulator mode must use project $_emulatorProjectId.');
    }

    final auth = FirebaseAuth.instanceFor(app: firebaseApp);
    await auth.useAuthEmulator(emulatorHost, 9099);
    firebaseAuth = auth;

    final storage = FirebaseStorage.instanceFor(app: firebaseApp);
    storage.useStorageEmulator(emulatorHost, 9199);
    firebaseStorage = storage;

    final firestore = FirebaseFirestore.instanceFor(app: firebaseApp);
    firestore.useFirestoreEmulator(emulatorHost, 8080);
    travelerDistrictCatalog = TravelerDistrictCatalog(
      auth: auth,
      firestore: firestore,
      allowVisitWrites: true,
    );
    visitedDistrictSetup = VisitedDistrictSetupService(
      auth: auth,
      firestore: firestore,
    );
    debugPrint(
      'MyYatra Firebase project: $_emulatorProjectId. '
      'Local Auth: $emulatorHost:9099. '
      'Local Firestore: $emulatorHost:8080. '
      'Local Storage: $emulatorHost:9199.',
    );
    final settings = firestore.settings;
    if (settings.sslEnabled == false &&
        _localEmulatorHosts.any((host) => settings.host == '$host:8080')) {
      final service = PlaceService(
        repository: FirestorePlaceRepository(firestore: firestore),
        beforeMutation: () async {
          if (!_enableEmulatorPlaceCrud ||
              !kDebugMode ||
              !await _verifyPlaceMutations(firestore)) {
            throw const PlaceServiceException(
              'The emulator rules or Place reference index could not be verified.',
            );
          }
        },
      );
      placeService = service;
      if (_enableEmulatorPlaceCrud && kDebugMode) {
        verifiedPlaceMutations = () async =>
            await _verifyPlaceMutations(firestore) ? service : null;
      }
    }
    districtService = DistrictService(
      repository: FirestoreDistrictRepository(firestore: firestore),
    );
    districtMutationService = districtService;
  } else {
    final options = DefaultFirebaseOptions.currentPlatform;
    if (useCloudFirebase && options.projectId != _cloudDebugProjectId) {
      throw StateError(
        'Cloud debug mode requires Firebase project $_cloudDebugProjectId.',
      );
    }
    final firebaseApp = await Firebase.initializeApp(options: options);
    final isMyYatraCloud =
        firebaseApp.options.projectId == _cloudDebugProjectId;
    if (isMyYatraCloud && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await FirebaseAppCheck.instanceFor(app: firebaseApp)
            .activate(providerAndroid: const AndroidPlayIntegrityProvider());
      } on FirebaseException catch (error) {
        debugPrint(
          'Firebase App Check could not initialize (${error.code}); '
          'AI explanations will use the template if requests are rejected.',
        );
      } on Object catch (error) {
        debugPrint(
          'Firebase App Check could not initialize '
          '(${error.runtimeType}); AI explanations will use the template '
          'if requests are rejected.',
        );
      }
    }
    final auth = FirebaseAuth.instanceFor(app: firebaseApp);
    final firestore = FirebaseFirestore.instanceFor(app: firebaseApp);
    firebaseStorage = FirebaseStorage.instanceFor(app: firebaseApp);
    travelerDistrictCatalog = TravelerDistrictCatalog(
      auth: auth,
      firestore: firestore,
      allowVisitWrites: isMyYatraCloud,
    );
    if (isMyYatraCloud) {
      visitedDistrictSetup = VisitedDistrictSetupService(
        auth: auth,
        firestore: firestore,
      );
    }
    if (useCloudFirebase) {
      if (firebaseApp.options.projectId != _cloudDebugProjectId) {
        throw StateError(
          'The Android Firebase app does not match $_cloudDebugProjectId.',
        );
      }
      firebaseAuth = auth;
      districtService = DistrictService(
        repository: FirestoreDistrictRepository(firestore: firestore),
      );
      districtMutationService = districtService;
      final cloudPlaces = PlaceService(
        repository: FirestorePlaceRepository(firestore: firestore),
        beforeMutation: () async {
          if (!await _cloudCatalogReady(firestore)) {
            throw const PlaceServiceException(
              'Could not verify the cloud catalog. Try again before saving.',
            );
          }
        },
      );
      placeService = cloudPlaces;
      verifiedPlaceMutations = () async =>
          await _cloudCatalogReady(firestore) ? cloudPlaces : null;
      debugPrint(
        'MyYatra Firebase project: $_cloudDebugProjectId. Cloud debug sign-in.',
      );
    }
  }

  runApp(
    MyApp(
      firebaseAuth: firebaseAuth,
      firebaseStorage: firebaseStorage,
      districtsStreamFactory: districtService?.getDistricts,
      districtMutationService: districtMutationService,
      placesStreamFactory: placeService?.getPlaces,
      verifiedPlaceMutations: verifiedPlaceMutations,
      visitedDistrictSetup: visitedDistrictSetup,
      travelerDistrictCatalog: travelerDistrictCatalog,
    ),
  );
}

@visibleForTesting
String? cloudDebugConfigurationError({
  required bool isAndroidDebug,
  bool districtEmulator = false,
  bool placeEmulator = false,
  bool emulatorHostSpecified = false,
}) {
  if (districtEmulator || placeEmulator || emulatorHostSpecified) {
    return 'MYYATRA_USE_CLOUD_FIREBASE cannot be combined with Firebase emulator flags.';
  }
  if (!isAndroidDebug) {
    return 'MYYATRA_USE_CLOUD_FIREBASE is available only in Android debug builds.';
  }
  return null;
}

Future<bool> _cloudCatalogReady(FirebaseFirestore firestore) async {
  if (firestore.app.options.projectId != _cloudDebugProjectId) return false;
  try {
    final index = await firestore
        .doc('internal/placeReferenceIndex')
        .get(const GetOptions(source: Source.server))
        .timeout(const Duration(seconds: 5));
    return index.data()?['initialized'] == true;
  } catch (_) {
    return false;
  }
}

Future<bool> _verifyPlaceMutations(FirebaseFirestore firestore) async {
  final settings = firestore.settings;
  final host = settings.host?.replaceFirst(RegExp(r':8080$'), '');
  if (host == null ||
      !_localEmulatorHosts.contains(host) ||
      settings.host != '$host:8080' ||
      settings.sslEnabled != false ||
      firestore.app.options.projectId != _emulatorProjectId) {
    return false;
  }
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  try {
    return await (() async {
      final endpoint = Uri(
        scheme: 'http',
        host: host,
        port: 8080,
        path: '/emulator/v1/projects/$_emulatorProjectId:ruleCoverage',
      );
      final request = await client.getUrl(endpoint);
      request.followRedirects = false;
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) return false;
      final coverage = jsonDecode(await utf8.decoder.bind(response).join());
      final files = coverage['rules']['files'] as List;
      if (files.length != 1) return false;
      final loaded = files.single['content'] as String;
      final expected = await rootBundle.loadString('firestore.rules');
      if (loaded.replaceAll('\r\n', '\n') !=
          expected.replaceAll('\r\n', '\n')) {
        return false;
      }
      final index = await firestore
          .doc('internal/placeReferenceIndex')
          .get(const GetOptions(source: Source.server));
      return index.data()?['initialized'] == true;
    })().timeout(const Duration(seconds: 5));
  } catch (_) {
    return false;
  } finally {
    client.close(force: true);
  }
}

@visibleForTesting
String emulatorHostForPlatform(String host, TargetPlatform platform) {
  if (platform == TargetPlatform.android &&
      const {'127.0.0.1', 'localhost', '::1'}.contains(host)) {
    return '10.0.2.2';
  }
  return host;
}

void _showEmulatorStartupProblem(String message) {
  runApp(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('MyYatra local Firebase setup')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(message, textAlign: TextAlign.center),
          ),
        ),
      ),
    ),
  );
}

Future<void> _verifyEmulatorsReachable(String host) async {
  const emulators = {9099: 'Auth', 8080: 'Firestore', 9199: 'Storage'};
  for (final entry in emulators.entries) {
    final port = entry.key;
    final emulator = entry.value;
    Socket? socket;
    try {
      socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 3),
      );
    } on Exception catch (error) {
      if (error is! SocketException && error is! TimeoutException) rethrow;
      throw StateError(
        'Could not reach the local $emulator Emulator at $host:$port. '
        'Start the demo-myyatra Auth, Firestore, and Storage emulators and rerun MyYatra.',
      );
    } finally {
      socket?.destroy();
    }
  }
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    this.firebaseAuth,
    this.firebaseStorage,
    this.districtsStreamFactory,
    this.districtMutationService,
    this.placesStreamFactory,
    this.verifiedPlaceMutations,
    this.visitedDistrictSetup,
    this.travelerDistrictCatalog,
  });

  final FirebaseAuth? firebaseAuth;
  final FirebaseStorage? firebaseStorage;
  final Stream<List<DistrictModel>> Function()? districtsStreamFactory;
  final DistrictMutationService? districtMutationService;
  final Stream<List<PlaceModel>> Function()? placesStreamFactory;
  final Future<PlaceService?> Function()? verifiedPlaceMutations;
  final VisitedDistrictSetupService? visitedDistrictSetup;
  final TravelerDistrictCatalog? travelerDistrictCatalog;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: Appearance.instance,
      builder: (context, mode, _) => MaterialApp(
        title: 'MyYatra',
        debugShowCheckedModeBanner: false,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: mode == ThemeMode.dark
              ? SystemUiOverlayStyle.light
              : SystemUiOverlayStyle.dark,
          child: child!,
        ),
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: mode,
        home: AuthGate(
          firebaseAuth: firebaseAuth,
          firebaseStorage: firebaseStorage,
          districtsStreamFactory: districtsStreamFactory,
          districtMutationService: districtMutationService,
          placesStreamFactory: placesStreamFactory,
          verifiedPlaceMutations: verifiedPlaceMutations,
          visitedDistrictSetup: visitedDistrictSetup,
          travelerDistrictCatalog: travelerDistrictCatalog,
        ),
      ),
    );
  }
}

enum _AuthGateView {
  checking,
  checkingAuthorization,
  signedOut,
  administrator,
  administratorGranted,
  administratorDenied,
  nonAdministrator,
  error,
}

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    this.signedInChanges,
    this.authorizationChecker,
    this.districtsStream,
    this.districtsStreamFactory,
    this.firebaseAuth,
    this.firebaseStorage,
    this.districtMutationService,
    this.placesStreamFactory,
    this.verifiedPlaceMutations,
    this.visitedDistrictSetup,
    this.travelerDistrictCatalog,
    this.signOut,
    this.idleTimeout = defaultIdleTimeout,
  });

  /// Emits the current signed-in state on login, logout, and token changes.
  /// Production uses FirebaseAuth.idTokenChanges(); tests inject this stream.
  final Stream<bool>? signedInChanges;
  final AdminAuthorizationChecker? authorizationChecker;
  final Stream<List<DistrictModel>>? districtsStream;
  final Stream<List<DistrictModel>> Function()? districtsStreamFactory;
  final FirebaseAuth? firebaseAuth;
  final FirebaseStorage? firebaseStorage;
  final DistrictMutationService? districtMutationService;
  final Stream<List<PlaceModel>> Function()? placesStreamFactory;
  final Future<PlaceService?> Function()? verifiedPlaceMutations;
  final VisitedDistrictSetupService? visitedDistrictSetup;
  final TravelerDistrictCatalog? travelerDistrictCatalog;
  final Future<void> Function()? signOut;

  /// How long nobody can touch the app before the user is signed out.
  /// Change [defaultIdleTimeout] in idle_timeout_gate.dart to adjust it.
  final Duration idleTimeout;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  // Keep one presentation across the signed-in idle timeout wrapper.
  final _startupKey = GlobalKey();

  late final Stream<bool> _signedInChanges;
  StreamSubscription<bool>? _authSubscription;
  _AuthGateView _view = _AuthGateView.checking;
  bool _hasAuthenticatedUser = false;
  int _requestId = 0;
  PlaceService? _placeMutations;
  bool _signedOutForInactivity = false;
  bool _adminEntry = false;
  bool _openVisitedSetupAfterRegistration = false;
  bool _openingRegistrationSetup = false;

  @override
  void initState() {
    super.initState();
    _signedInChanges =
        widget.signedInChanges ??
        (widget.firebaseAuth ?? FirebaseAuth.instance).idTokenChanges().map(
          (user) => user != null,
        );
    _listenForAuthentication();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  void _listenForAuthentication() {
    _authSubscription?.cancel();
    _authSubscription = _signedInChanges.listen(
      _onSignedInChanged,
      onError: (Object _) {
        if (!mounted) return;
        ++_requestId;
        _showAccessScreen(_AuthGateView.error);
      },
    );
  }

  void _onSignedInChanged(bool isSignedIn) {
    if (!mounted) return;
    final wasAuthenticated = _hasAuthenticatedUser;
    _hasAuthenticatedUser = isSignedIn;
    if (!isSignedIn) {
      ++_requestId;
      if (wasAuthenticated) _adminEntry = false;
      _showAccessScreen(_AuthGateView.signedOut, closeRoutes: wasAuthenticated);
      return;
    }
    _signedOutForInactivity = false;
    _checkAdministrator(forceRefresh: false);
  }

  Future<void> _checkAdministrator({required bool forceRefresh}) async {
    if (!mounted) return;
    final requestId = ++_requestId;
    setState(() => _view = _AuthGateView.checkingAuthorization);
    try {
      final checker =
          widget.authorizationChecker ??
          AdminAuthorizationService(auth: widget.firebaseAuth);
      final isAdministrator = await checker.isCurrentUserAdmin(
        forceRefresh: forceRefresh,
      );
      if (!mounted || requestId != _requestId) return;
      final placeMutations = isAdministrator
          ? await widget.verifiedPlaceMutations?.call()
          : null;
      if (!mounted || requestId != _requestId) return;
      if (!isAdministrator) {
        _showAccessScreen(
          _adminEntry
              ? _AuthGateView.administratorDenied
              : _AuthGateView.nonAdministrator,
        );
        return;
      }
      setState(() {
        _placeMutations = placeMutations;
        _view = _adminEntry
            ? _AuthGateView.administratorGranted
            : _AuthGateView.administrator;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      _showAccessScreen(_AuthGateView.error);
    }
  }

  void _showAccessScreen(_AuthGateView view, {bool closeRoutes = true}) {
    setState(() {
      _placeMutations = null;
      _view = view;
    });
    if (closeRoutes) {
      _closeProtectedRoutes();
    }
  }

  Future<void> _retryAuthorization() async {
    if (_hasAuthenticatedUser) {
      await _checkAdministrator(forceRefresh: true);
    } else {
      setState(() => _view = _AuthGateView.checking);
      _listenForAuthentication();
    }
  }

  Future<void> _signOut({bool inactive = false}) async {
    _signedOutForInactivity = inactive;
    try {
      if (widget.signOut != null) {
        await widget.signOut!();
      } else {
        await (widget.firebaseAuth ?? FirebaseAuth.instance).signOut();
      }
    } catch (_) {
      if (!mounted) return;
      _showAccessScreen(_AuthGateView.error);
    }
  }

  /// Called by [IdleTimeoutGate] when nobody has touched the app for too long.
  Future<void> _signOutBecauseIdle() => _signOut(inactive: true);

  /// Closes any screens that were opened on top of the gate (forms, dialogs),
  /// so nothing protected stays visible after the user signs out.
  void _closeProtectedRoutes() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Navigator.maybeOf(context)?.popUntil((route) => route.isFirst);
      _maybeOpenVisitedSetupAfterRegistration();
    });
  }

  void _registrationCompleted() {
    if (widget.visitedDistrictSetup == null) return;
    _openVisitedSetupAfterRegistration = true;
    _maybeOpenVisitedSetupAfterRegistration();
  }

  void _maybeOpenVisitedSetupAfterRegistration() {
    if (!_openVisitedSetupAfterRegistration || _openingRegistrationSetup) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_openVisitedSetupAfterRegistration ||
          _openingRegistrationSetup ||
          _view != _AuthGateView.nonAdministrator ||
          widget.visitedDistrictSetup == null ||
          Navigator.maybeOf(context)?.canPop() == true) {
        return;
      }
      _openVisitedSetupAfterRegistration = false;
      _openingRegistrationSetup = true;
      _openVisitedDistrictSetup();
      _openingRegistrationSetup = false;
    });
  }

  User? get _signedInUser {
    final auth =
        widget.firebaseAuth ??
        (widget.signedInChanges == null ? FirebaseAuth.instance : null);
    return auth?.currentUser;
  }

  @override
  Widget build(BuildContext context) {
    final screen = StartupPresentation(
      key: _startupKey,
      destination: _buildScreen(),
    );
    if (!_hasAuthenticatedUser) return screen;
    return IdleTimeoutGate(
      timeout: widget.idleTimeout,
      onTimeout: _signOutBecauseIdle,
      child: screen,
    );
  }

  PlaceService? _authorizedPlaceMutations() =>
      _view == _AuthGateView.administrator ? _placeMutations : null;

  void _openAdminScreen(Widget Function() buildScreen) {
    if (_view != _AuthGateView.administrator) return;
    Navigator.of(context)
        .push<void>(MaterialPageRoute<void>(builder: (_) => buildScreen()));
  }

  void _openVisitedDistrictSetup() {
    final setup = widget.visitedDistrictSetup;
    if (setup == null || _view != _AuthGateView.nonAdministrator) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (routeContext) {
          Future<void> finish(Set<String> ids) async {
            await setup.complete(ids);
            if (routeContext.mounted &&
                ModalRoute.of(routeContext)?.isCurrent == true) {
              Navigator.of(routeContext).pop();
            }
          }

          return VisitedDistrictsScreen(
            onSkip: () => finish(const {}),
            onFinish: finish,
          );
        },
      ),
    );
  }

  Future<void> _openDistrictMap() async {
    final catalog = widget.travelerDistrictCatalog;
    if (catalog == null || _view != _AuthGateView.nonAdministrator) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DistrictMapScreen(
          watchDistricts: catalog.districts.getDistricts,
          watchVisited: catalog.watchVisitedIds,
          watchRecommendations: catalog.recommendations,
          onOpenDistrict: _openDistrict,
        ),
      ),
    );
  }

  void _openDistrict(NepalDistrict district) {
    final catalog = widget.travelerDistrictCatalog;
    if (catalog == null || _view != _AuthGateView.nonAdministrator) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DistrictDetailScreen(
          district: district,
          watchDistrict: () => catalog.districts.watchDistrict(district.id),
          watchCulturalInfo: catalog.districts.watchCulturalInfo,
          watchPlaces: () => catalog.places.getPlacesForDistrict(district.id),
          watchVisited: catalog.watchVisitedIds,
          onMarkVisited: catalog.allowVisitWrites
              ? () => catalog.markVisited(district.id)
              : null,
          onRecordPlaceVisit: catalog.allowVisitWrites
              ? (placeId, date, rating) => catalog.recordPlaceVisit(
                  districtId: district.id,
                  placeId: placeId,
                  visitedAt: date,
                  rating: rating,
                )
              : null,
        ),
      ),
    );
  }

  void _openProfile() {
    if (_view != _AuthGateView.nonAdministrator) return;
    final auth = widget.firebaseAuth ?? FirebaseAuth.instance;
    final firestore = FirebaseFirestore.instanceFor(app: auth.app);
    final storage =
        widget.firebaseStorage ?? FirebaseStorage.instanceFor(app: auth.app);
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(
          auth: auth,
          firestore: firestore,
          storage: storage,
          onSignOut: () => _signOut(),
        ),
      ),
    );
  }

  Widget? _buildScreen() {
    switch (_view) {
      case _AuthGateView.checking:
      case _AuthGateView.checkingAuthorization:
        if (_adminEntry) {
          return const AdminAuthorizationScreen(
            title: 'Authorizing Access',
            message: 'Checking your Firebase administrator role.',
            icon: Icons.admin_panel_settings_outlined,
            loading: true,
          );
        }
        return null;
      case _AuthGateView.signedOut:
        if (_adminEntry) {
          return AdminLoginScreen(
            signIn: (email, password) async {
              final auth = widget.firebaseAuth ?? FirebaseAuth.instance;
              await auth.signInWithEmailAndPassword(
                email: email,
                password: password,
              );
            },
            onBack: () => setState(() => _adminEntry = false),
          );
        }
        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: LoginScreen(
            auth: widget.firebaseAuth,
            useEmulator: _enableEmulatorDistrictCrud,
            onRegistrationComplete: _registrationCompleted,
            notice: _signedOutForInactivity
                ? 'You were signed out because you were inactive. '
                      'Please sign in again.'
                : null,
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: TextButton(
              onPressed: () => setState(() => _adminEntry = true),
              child: const Text('Administrator sign-in'),
            ),
          ),
        );
      case _AuthGateView.administratorGranted:
        return AdminAuthorizationScreen(
          title: 'Access Granted',
          message: 'Administrator access verified.',
          icon: Icons.verified_user_outlined,
          granted: true,
          actionLabel: 'Continue to Dashboard',
          onAction: () => setState(() {
            _adminEntry = false;
            _view = _AuthGateView.administrator;
          }),
          onSignOut: _signOut,
        );
      case _AuthGateView.administratorDenied:
        return AdminAuthorizationScreen(
          title: 'Access Denied',
          message: 'This account does not have administrator access.',
          icon: Icons.lock_outline,
          actionLabel: 'Back to App',
          onAction: () {
            _adminEntry = false;
            _showAccessScreen(_AuthGateView.nonAdministrator);
          },
          onSignOut: _signOut,
        );
      case _AuthGateView.administrator:
        return AdminDashboardScreen(
          watchDistricts: widget.districtsStreamFactory,
          watchPlaces: widget.placesStreamFactory,
          onSignOut: _signOut,
          onRefreshAuthorization: _retryAuthorization,
          onManageDistricts: () => _openAdminScreen(
            () => DistrictManagementScreen(
              districtsStream: widget.districtsStream,
              districtsStreamFactory: widget.districtsStreamFactory,
              // District writes are independently protected by the verified
              // admin route and Firestore district rules. Place catalog
              // preflight should not disable district editing.
              mutationService: widget.districtMutationService,
              placesStreamFactory: widget.placesStreamFactory,
              placeMutations: _authorizedPlaceMutations,
              signOut: _signOut,
              isAdministrator: true,
            ),
          ),
          onManagePlaces: () => _openAdminScreen(
            () => PlaceManagementScreen(
              districtsStream: widget.districtsStream,
              districtsStreamFactory: widget.districtsStreamFactory,
              placesStreamFactory: widget.placesStreamFactory,
              placeMutations: _authorizedPlaceMutations,
              signOut: _signOut,
              isAdministrator: true,
            ),
          ),
        );
      case _AuthGateView.nonAdministrator:
        final catalog = widget.travelerDistrictCatalog;
        final user = _signedInUser;
        final userAuth = user == null
            ? null
            : widget.firebaseAuth ?? FirebaseAuth.instance;
        return DashboardScreen(
          key: ValueKey(user?.uid),
          authDisplayName: user?.displayName,
          firebaseAuth: userAuth,
          watchProfileName: catalog?.watchProfileName,
          watchVisited: catalog?.watchVisitedIds,
          watchJourneyVisits: catalog?.watchVisits,
          watchJourneyPlaces: catalog?.places.getPlaces,
          journeyDnaStore: catalog == null || user == null || userAuth == null
              ? null
              : FirestoreJourneyDnaStore(
                  auth: userAuth,
                  firestore: FirebaseFirestore.instanceFor(app: userAuth.app),
                  uid: user.uid,
                  emulatorWrites: kDebugMode && _enableEmulatorDistrictCrud,
                ),
          watchDistricts: catalog?.districts.getDistricts,
          watchRecommendations: catalog?.recommendations,
          loadCulturalInfo: catalog?.districts.getCulturalInfo,
          onSignOut: _signOut,
          onRefreshAuthorization: () => _checkAdministrator(forceRefresh: true),
          watchVisitedDistrictSetupComplete:
              widget.visitedDistrictSetup?.watchCompletion,
          onVisitedDistrictSetup: widget.visitedDistrictSetup == null
              ? null
              : _openVisitedDistrictSetup,
          onExploreDistricts: catalog == null ? null : _openDistrictMap,
          onOpenDistrict: catalog == null
              ? null
              : (district) {
                  final canonical = NepalDistrictDirectory.byId(district.id);
                  if (canonical != null) _openDistrict(canonical);
                },
          onOpenProfile: _openProfile,
        );
      case _AuthGateView.error:
        if (_adminEntry) {
          return AdminAuthorizationScreen(
            title: 'Authorization could not be checked',
            message: 'Check your connection and try again.',
            icon: Icons.cloud_off_outlined,
            actionLabel: 'Retry',
            onAction: _retryAuthorization,
            onSignOut: _signOut,
          );
        }
        return _AuthorizationMessage(
          title: 'Authorization could not be checked',
          message:
              'Check your internet connection and try again. District '
              'management remains unavailable until authorization is verified.',
          primaryActionLabel: 'Retry',
          onPrimaryAction: _retryAuthorization,
          onSignOut: _signOut,
        );
    }
  }
}

class _AuthorizationMessage extends StatelessWidget {
  const _AuthorizationMessage({
    required this.title,
    required this.message,
    required this.primaryActionLabel,
    required this.onPrimaryAction,
    required this.onSignOut,
  });

  static const Color maroon = AppColors.maroon;

  final String title;
  final String message;
  final String primaryActionLabel;
  final VoidCallback onPrimaryAction;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: maroon,
        foregroundColor: Colors.white,
        title: const Text('MyYatra'),
        actions: [
          IconButton(
            tooltip: 'Log out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.admin_panel_settings,
                  color: Theme.of(context).colorScheme.primary,
                  size: 52,
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(message, textAlign: TextAlign.center),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: onPrimaryAction,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: maroon,
                    foregroundColor: Colors.white,
                  ),
                  child: Text(primaryActionLabel),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
