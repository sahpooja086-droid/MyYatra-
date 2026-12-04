import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'data/nepal_district_directory.dart';
import 'firebase_options.dart';
import 'models/district_model.dart';
import 'models/place_model.dart';
import 'screens/admin/admin_dashboard_screen.dart';
import 'screens/admin/district_management_screen.dart';
import 'screens/admin/place_management_screen.dart';
import 'screens/auth/idle_timeout_gate.dart';
import 'screens/auth/login_screen.dart';
import 'screens/dashboard/dashboard_screen.dart';
import 'screens/districts/district_detail_screen.dart';
import 'screens/districts/district_map_screen.dart';
import 'screens/onboarding/visited_districts_screen.dart';
import 'screens/planning/planning_form_screen.dart';
import 'screens/planning/recommendations_screen.dart';
import 'services/admin_authorization_service.dart';
import 'services/district_mutation_service.dart';
import 'services/district_service.dart';
import 'models/planning_preferences.dart';
import 'services/place_service.dart';
import 'services/planning_preferences_service.dart';
import 'services/recommendation_service.dart';
import 'services/traveler_district_catalog.dart';
import 'services/visited_district_setup_service.dart';
import 'widgets/myyatra_logo.dart';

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
);

Future<void> main() async {
  if (_useCloudFirebase) {
    final error = cloudDebugConfigurationError(
      isAndroidDebug:
          kDebugMode &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android,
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

  if (kDebugMode &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !_enableEmulatorDistrictCrud &&
      !_useCloudFirebase) {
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
  DistrictService? districtService;
  DistrictMutationService? districtMutationService;
  PlaceService? placeService;
  Future<PlaceService?> Function()? verifiedPlaceMutations;
  VisitedDistrictSetupService? visitedDistrictSetup;
  TravelerDistrictCatalog? travelerDistrictCatalog;
  PlanningPreferencesService? planningPreferences;
  RecommendationService? recommendationService;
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

    final firestore = FirebaseFirestore.instanceFor(app: firebaseApp);
    firestore.useFirestoreEmulator(emulatorHost, 8080);
    planningPreferences = PlanningPreferencesService(
      auth: auth,
      firestore: firestore,
    );
    final recommendations = RecommendationService(
      auth: auth,
      firestore: firestore,
      preferences: planningPreferences,
    );
    recommendationService = recommendations;
    travelerDistrictCatalog = TravelerDistrictCatalog(
      auth: auth,
      firestore: firestore,
      allowVisitWrites: true,
      recommendations: recommendations.watchIds,
    );
    visitedDistrictSetup = VisitedDistrictSetupService(
      auth: auth,
      firestore: firestore,
    );
    debugPrint(
      'MyYatra Firebase project: $_emulatorProjectId. '
      'Local Auth: $emulatorHost:9099. Local Firestore: $emulatorHost:8080.',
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
    if (_useCloudFirebase && options.projectId != _cloudDebugProjectId) {
      throw StateError(
        'Cloud debug mode requires Firebase project $_cloudDebugProjectId.',
      );
    }
    final firebaseApp = await Firebase.initializeApp(options: options);
    final auth = FirebaseAuth.instanceFor(app: firebaseApp);
    final firestore = FirebaseFirestore.instanceFor(app: firebaseApp);
    final isMyYatraCloud =
        firebaseApp.options.projectId == _cloudDebugProjectId;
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
    if (_useCloudFirebase) {
      if (firebaseApp.options.projectId != _cloudDebugProjectId) {
        throw StateError(
          'The Android Firebase app does not match $_cloudDebugProjectId.',
        );
      }
      firebaseAuth = auth;
      planningPreferences = PlanningPreferencesService(
        auth: auth,
        firestore: firestore,
      );
      recommendationService = RecommendationService(
        auth: auth,
        firestore: firestore,
        preferences: planningPreferences,
      );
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
    travelerDistrictCatalog = TravelerDistrictCatalog(
      auth: auth,
      firestore: firestore,
      allowVisitWrites: firebaseApp.options.projectId == _cloudDebugProjectId,
      recommendations: recommendationService?.watchIds,
    );
  }

  runApp(
    MyApp(
      firebaseAuth: firebaseAuth,
      districtsStreamFactory: districtService?.getDistricts,
      districtMutationService: districtMutationService,
      placesStreamFactory: placeService?.getPlaces,
      verifiedPlaceMutations: verifiedPlaceMutations,
      visitedDistrictSetup: visitedDistrictSetup,
      travelerDistrictCatalog: travelerDistrictCatalog,
      planningPreferences: planningPreferences,
      recommendationService: recommendationService,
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
  for (final port in [9099, 8080]) {
    final emulator = port == 9099 ? 'Auth' : 'Firestore';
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
        'Start both demo-myyatra emulators and rerun MyYatra.',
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
    this.districtsStreamFactory,
    this.districtMutationService,
    this.placesStreamFactory,
    this.verifiedPlaceMutations,
    this.visitedDistrictSetup,
    this.travelerDistrictCatalog,
    this.planningPreferences,
    this.recommendationService,
  });

  final FirebaseAuth? firebaseAuth;
  final Stream<List<DistrictModel>> Function()? districtsStreamFactory;
  final DistrictMutationService? districtMutationService;
  final Stream<List<PlaceModel>> Function()? placesStreamFactory;
  final Future<PlaceService?> Function()? verifiedPlaceMutations;
  final VisitedDistrictSetupService? visitedDistrictSetup;
  final TravelerDistrictCatalog? travelerDistrictCatalog;
  final PlanningPreferencesService? planningPreferences;
  final RecommendationService? recommendationService;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyYatra',
      debugShowCheckedModeBanner: false,
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: child!,
      ),
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF8E2442)),
        useMaterial3: true,
      ),
      home: AuthGate(
        firebaseAuth: firebaseAuth,
        districtsStreamFactory: districtsStreamFactory,
        districtMutationService: districtMutationService,
        placesStreamFactory: placesStreamFactory,
        verifiedPlaceMutations: verifiedPlaceMutations,
        visitedDistrictSetup: visitedDistrictSetup,
        travelerDistrictCatalog: travelerDistrictCatalog,
        planningPreferences: planningPreferences,
        recommendationService: recommendationService,
      ),
    );
  }
}

enum _AuthGateView {
  checking,
  checkingAuthorization,
  signedOut,
  administrator,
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
    this.districtMutationService,
    this.placesStreamFactory,
    this.verifiedPlaceMutations,
    this.visitedDistrictSetup,
    this.travelerDistrictCatalog,
    this.planningPreferences,
    this.recommendationService,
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
  final DistrictMutationService? districtMutationService;
  final Stream<List<PlaceModel>> Function()? placesStreamFactory;
  final Future<PlaceService?> Function()? verifiedPlaceMutations;
  final VisitedDistrictSetupService? visitedDistrictSetup;
  final TravelerDistrictCatalog? travelerDistrictCatalog;
  final PlanningPreferencesService? planningPreferences;
  final RecommendationService? recommendationService;
  final Future<void> Function()? signOut;

  /// How long nobody can touch the app before the user is signed out.
  /// Change [defaultIdleTimeout] in idle_timeout_gate.dart to adjust it.
  final Duration idleTimeout;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  static const Color maroon = Color(0xFF8E2442);
  static const Color cream = Color(0xFFFFF9E9);

  late final Stream<bool> _signedInChanges;
  StreamSubscription<bool>? _authSubscription;
  _AuthGateView _view = _AuthGateView.checking;
  bool _hasAuthenticatedUser = false;
  int _requestId = 0;
  PlaceService? _placeMutations;
  Stream<bool>? _visitedDistrictCompletion;
  StreamSubscription<PlanningPreferences?>? _planningPreferencesSubscription;
  PlanningPreferences? _planningPreferencesValue;
  bool _signedOutForInactivity = false;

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
    _planningPreferencesSubscription?.cancel();
    super.dispose();
  }

  void _listenForPlanningPreferences() {
    _planningPreferencesSubscription?.cancel();
    _planningPreferencesValue = null;
    final service = widget.planningPreferences;
    if (service == null) return;
    _planningPreferencesSubscription = service.watch().listen(
      (preferences) => _planningPreferencesValue = preferences,
      onError: (Object _) => _planningPreferencesValue = null,
    );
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
        _visitedDistrictCompletion = widget.visitedDistrictSetup
            ?.watchCompletion();
        _listenForPlanningPreferences();
        _showAccessScreen(_AuthGateView.nonAdministrator);
        return;
      }
      setState(() {
        _placeMutations = placeMutations;
        _view = _AuthGateView.administrator;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      _showAccessScreen(_AuthGateView.error);
    }
  }

  void _showAccessScreen(_AuthGateView view, {bool closeRoutes = true}) {
    setState(() {
      _placeMutations = null;
      if (view != _AuthGateView.nonAdministrator) {
        _visitedDistrictCompletion = null;
        _planningPreferencesSubscription?.cancel();
        _planningPreferencesSubscription = null;
        _planningPreferencesValue = null;
      }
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
    });
  }

  /// Only used to show "Signed in as ..." on the dashboard.
  String? _signedInEmail() {
    final auth =
        widget.firebaseAuth ??
        (widget.signedInChanges == null ? FirebaseAuth.instance : null);
    return auth?.currentUser?.email;
  }

  @override
  Widget build(BuildContext context) {
    final screen = _buildScreen();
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

  void _openPlanningForm() {
    final service = widget.planningPreferences;
    if (service == null || _view != _AuthGateView.nonAdministrator) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PlanningFormScreen(
          initial: _planningPreferencesValue,
          onSave: service.save,
        ),
      ),
    );
  }

  void _openRecommendations() {
    final preferences = widget.planningPreferences;
    final recommendations = widget.recommendationService;
    if (preferences == null ||
        recommendations == null ||
        _view != _AuthGateView.nonAdministrator) {
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RecommendationsScreen(
          watchPreferences: preferences.watch,
          watchResults: recommendations.watchResults,
          onChangePreferences: _openPlanningForm,
          onOpenDistrict: _openDistrictDetail,
        ),
      ),
    );
  }

  void _openDistrictDetail(NepalDistrict district) {
    final catalog = widget.travelerDistrictCatalog;
    if (catalog == null || _view != _AuthGateView.nonAdministrator) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (mapContext) => DistrictMapScreen(
          watchDistricts: catalog.districts.getDistricts,
          watchVisited: catalog.watchVisitedIds,
          watchRecommendations: catalog.recommendations,
          onOpenDistrict: (district) {
            if (_view != _AuthGateView.nonAdministrator) return;
            Navigator.of(mapContext).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => DistrictDetailScreen(
                  district: district,
                  watchDistrict: () =>
                      catalog.districts.watchDistrict(district.id),
                  watchPlaces: () =>
                      catalog.places.getPlacesForDistrict(district.id),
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
          },
        ),
      ),
    );
  }

  Widget _buildScreen() {
    switch (_view) {
      case _AuthGateView.checking:
      case _AuthGateView.checkingAuthorization:
        return Scaffold(
          backgroundColor: cream,
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const MyYatraLogo(size: MyYatraLogoSize.medium),
                const SizedBox(height: 24),
                const CircularProgressIndicator(color: maroon),
                const SizedBox(height: 16),
                Text(
                  'Checking administrator authorization…',
                  style: const TextStyle(color: maroon),
                ),
              ],
            ),
          ),
        );
      case _AuthGateView.signedOut:
        return LoginScreen(
          auth: widget.firebaseAuth,
          useEmulator: _enableEmulatorDistrictCrud,
          notice: _signedOutForInactivity
              ? 'You were signed out because you were inactive. '
                    'Please sign in again.'
              : null,
        );
      case _AuthGateView.administrator:
        return AdminDashboardScreen(
          onSignOut: _signOut,
          onManageDistricts: () => _openAdminScreen(
            () => DistrictManagementScreen(
              districtsStream: widget.districtsStream,
              districtsStreamFactory: widget.districtsStreamFactory,
              mutationService: _useCloudFirebase && _placeMutations == null
                  ? null
                  : widget.districtMutationService,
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
        return DashboardScreen(
          email: _signedInEmail(),
          onSignOut: _signOut,
          onRefreshAuthorization: () => _checkAdministrator(forceRefresh: true),
          visitedDistrictCompletion: _visitedDistrictCompletion,
          onVisitedDistrictSetup: _openVisitedDistrictSetup,
          onExploreDistricts: widget.travelerDistrictCatalog == null
              ? null
              : _openDistrictMap,
          onPlanTrip: widget.planningPreferences == null
              ? null
              : _openPlanningForm,
          onOpenRecommendations: widget.recommendationService == null
              ? null
              : _openRecommendations,
        );
      case _AuthGateView.error:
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

  static const Color maroon = Color(0xFF8E2442);
  static const Color cream = Color(0xFFFFF9E9);

  final String title;
  final String message;
  final String primaryActionLabel;
  final VoidCallback onPrimaryAction;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: cream,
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
                const Icon(Icons.admin_panel_settings, color: maroon, size: 52),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: maroon,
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
