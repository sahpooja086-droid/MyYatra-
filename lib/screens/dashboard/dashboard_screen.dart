import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

import '../../data/data_use_inputs.dart';
import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../models/journey_dna.dart';
import '../../models/journey_models.dart';
import '../../models/place_model.dart';
import '../../models/user_profile.dart';
import '../../models/recommendation_filters.dart';
import '../../services/district_visits_service.dart';
import '../../services/insights_service.dart';
import '../../services/journey_dna_explanation_service.dart';
import '../../services/journey_dna_service.dart';
import '../../services/live_recommendation_provider.dart';
import '../../services/personal_travel_service.dart';
import '../../services/regional_progress_service.dart';
import '../../services/review_service.dart';
import '../../services/saved_travel_preferences.dart';
import '../../services/travel_habits_service.dart';
import '../../models/visit_model.dart';
import '../../widgets/myyatra_logo.dart';
import '../auth/register_screen.dart' show showPrivacyPolicy;
import '../recommendations/recommendations_screen.dart';
import '../culture/explore_culture_screen.dart';
import '../recommendations/yatra_planner_screen.dart';
import '../insights/journey_insights_screen.dart';
import '../journal/journal_screen.dart';
import '../photos/photos_screen.dart';
import '../regional/regional_progress_screen.dart';
import '../reviews/my_reviews_screen.dart';
import '../settings/preferences_screen.dart';
import '../settings/settings_screen.dart';
import '../../services/travel_interest_service.dart';
import '../settings/travel_habits_screen.dart';
import '../visits/district_map_screen.dart';
import '../visits/visits_screen.dart';
import 'dashboard_sections.dart';
import 'journey_dna_screen.dart';
import 'paper_dashboard.dart';
import 'travel_passport.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onSignOut,
    this.authDisplayName,
    this.firebaseAuth,
    this.firestore,
    this.watchProfileName,
    this.watchVisited,
    this.watchDistricts,
    this.watchRecommendations,
    this.watchRankedRecommendations,
    this.loadRecommendationPreferences,
    this.watchSavedPreferences,
    this.watchJourneyVisits,
    this.watchJourneyPlaces,
    this.watchStoredDnaScores,
    this.journeyDnaStore,
    this.journeyDnaPreferences = const JourneyDnaPreferences(),
    this.journeyDnaExplanationService = const JourneyDnaExplanationService(),
    this.onRefreshAuthorization,
    this.watchVisitedDistrictSetupComplete,
    this.onVisitedDistrictSetup,
    this.onExploreDistricts,
    this.onOpenDistrict,
    this.loadCulturalInfo,
    this.onOpenProfile,
  });

  final VoidCallback onSignOut;
  final String? authDisplayName;
  final FirebaseAuth? firebaseAuth;
  final FirebaseFirestore? firestore;
  final Stream<String?> Function()? watchProfileName;
  final Stream<Set<String>> Function()? watchVisited;
  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final Stream<Set<String>> Function()? watchRecommendations;
  final WatchRankedRecommendations? watchRankedRecommendations;
  final LoadRecommendationPreferences? loadRecommendationPreferences;
  final Stream<SavedTravelPreferences> Function()? watchSavedPreferences;
  final Stream<List<VisitModel>> Function()? watchJourneyVisits;
  final Stream<List<PlaceModel>> Function()? watchJourneyPlaces;
  final Stream<Map<String, int>?> Function()? watchStoredDnaScores;
  final JourneyDnaStore? journeyDnaStore;
  final JourneyDnaPreferences journeyDnaPreferences;
  final JourneyDnaExplanationService journeyDnaExplanationService;
  final VoidCallback? onRefreshAuthorization;
  final Stream<bool> Function()? watchVisitedDistrictSetupComplete;
  final VoidCallback? onVisitedDistrictSetup;
  final Future<void> Function()? onExploreDistricts;
  final ValueChanged<DistrictModel>? onOpenDistrict;
  final LoadDistrictCulture? loadCulturalInfo;
  final VoidCallback? onOpenProfile;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _liveRecommendationProvider = const LiveRecommendationProvider();
  Map<String, int>? _persistedInsightsScores;
  Map<String, int>? _latestInsightsScores;
  bool _persistingInsightsScores = false;
  late final _journeyDna = JourneyDnaService(
    watchVisited: widget.watchVisited == null ? null : _watchJourneyDistrictIds,
    watchVisits: widget.watchJourneyVisits,
    watchDistricts: widget.watchDistricts,
    watchPlaces: widget.watchJourneyPlaces,
    store: widget.journeyDnaStore,
    preferences: widget.journeyDnaPreferences,
    watchPreferences: _watchSavedPreferences == null
        ? null
        : () => _watchSavedPreferences().map((saved) => saved.journeyDna),
  );

  FirebaseAuth? get _sessionAuth {
    final store = widget.journeyDnaStore;
    return widget.firebaseAuth ??
        (store is FirestoreJourneyDnaStore ? store.sessionAuth : null);
  }

  late final Stream<SavedTravelPreferences> Function()? _watchSavedPreferences =
      widget.watchSavedPreferences ?? _firestorePreferences();

  Stream<SavedTravelPreferences> Function()? _firestorePreferences() {
    final store = widget.journeyDnaStore;
    if (store is! FirestoreJourneyDnaStore || !store.isCurrentOwner) {
      return null;
    }
    final auth = store.sessionAuth;
    final uid = auth.currentUser?.uid;
    if (uid == null) return null;
    return FirestoreSavedTravelPreferences(auth, uid).watch;
  }

  final _journeyVisitedIds = StreamController<Set<String>>();

  Stream<Set<String>> _watchJourneyDistrictIds() {
    return widget.watchVisited!().transform(
      StreamTransformer<Set<String>, Set<String>>.fromHandlers(
        handleData: (ids, sink) {
          _journeyVisitedIds.add(ids);
          sink.add(ids);
        },
        handleError: (error, stack, sink) {
          _journeyVisitedIds.addError(error, stack);
          sink.addError(error, stack);
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    TravelProfileSync.instance.session = _sessionAuth;
    _journeyDna.addListener(_syncPersistedDnaScores);
    _journeyDna.start();
  }

  void _syncPersistedDnaScores() {
    final result = _journeyDna.result;
    if (result == null || result.basis == JourneyDnaBasis.insufficientData) {
      return;
    }
    final scores = Map<String, int>.unmodifiable(result.scores);
    if (_scoresEqual(_persistedInsightsScores, scores)) {
      return;
    }
    _latestInsightsScores = scores;
    if (!_persistingInsightsScores) unawaited(_persistLatestDnaScores());
  }

  bool _scoresEqual(Map<String, int>? left, Map<String, int> right) =>
      left != null &&
      left.length == right.length &&
      right.entries.every((entry) => left[entry.key] == entry.value);

  Future<void> _persistLatestDnaScores() async {
    if (_persistingInsightsScores) return;
    _persistingInsightsScores = true;
    try {
      while (_latestInsightsScores != null) {
        final target = _latestInsightsScores!;
        if (_scoresEqual(_persistedInsightsScores, target)) {
          _latestInsightsScores = null;
          return;
        }
        try {
          final auth = _sessionAuth;
          final owner = auth?.currentUser;
          if (auth == null || owner == null) {
            throw StateError('No authenticated owner is available.');
          }
          final saved = await TravelProfileSync.instance.refreshNow(auth: auth);
          if (saved != null && !_scoresEqual(saved.dnaScores, target)) {
            throw StateError(
              'Saved insight scores did not match the live Journey DNA scores.',
            );
          }
          _persistedInsightsScores = target;
          debugPrint(
            'Journey DNA scores saved to users/${owner.uid}/insights/current: ${target.toString()}',
          );
        } catch (error) {
          final auth = _sessionAuth;
          final details = error is FirebaseException
              ? 'Firebase code=${error.code}, message=${error.message}'
              : error.toString();
          debugPrint(
            'Journey DNA score save failed for users/${auth?.currentUser?.uid ?? '<signed-out>'}/insights/current: $details',
          );
          if (_scoresEqual(_latestInsightsScores, target)) {
            _latestInsightsScores = null;
            return;
          }
        }
        if (_scoresEqual(_latestInsightsScores, target)) {
          _latestInsightsScores = null;
        }
      }
    } finally {
      _persistingInsightsScores = false;
      if (_latestInsightsScores != null) {
        unawaited(_persistLatestDnaScores());
      }
    }
  }

  @override
  void dispose() {
    _journeyDna.removeListener(_syncPersistedDnaScores);
    if (identical(TravelProfileSync.instance.session, _sessionAuth)) {
      TravelProfileSync.instance.session = null;
    }
    _journeyDna.dispose();
    unawaited(_journeyVisitedIds.close());
    super.dispose();
  }

  static const _features = [
    (
      'Explore Places',
      'Discover places, culture and experiences',
      Icons.landscape_outlined,
      AppColors.rose,
    ),
    (
      'Explore Culture',
      'Discover local festivals and traditional foods',
      Icons.temple_buddhist_outlined,
      AppColors.sand,
    ),
    (
      'AI Recommendations',
      'Personalized places for your next trip',
      Icons.auto_awesome,
      AppColors.sand,
    ),
    (
      'Journey DNA',
      'Your unique travel personality',
      Icons.biotech_outlined,
      AppColors.lavender,
    ),
    (
      'Exploration Gap',
      "See what you're missing in Nepal",
      Icons.track_changes,
      AppColors.blue,
    ),
    (
      'Plan a Trip',
      'Create and manage your travel plan',
      Icons.calendar_month_outlined,
      AppColors.green,
    ),
    (
      'Favourites',
      'Your saved districts and places',
      Icons.bookmark_border,
      AppColors.blush,
    ),
    (
      'My Visits',
      'Places you have explored',
      Icons.place_outlined,
      AppColors.rose,
    ),
    (
      'My District Map',
      'Mark districts you have visited',
      Icons.public,
      AppColors.blue,
    ),
    (
      'My Journal',
      'Private travel memories',
      Icons.menu_book_outlined,
      AppColors.lavender,
    ),
    (
      'My Photos',
      'Kept in your private folder',
      Icons.photo_library_outlined,
      AppColors.sand,
    ),
    (
      'My Reviews',
      'Public, display name only',
      Icons.reviews_outlined,
      AppColors.blush,
    ),
    (
      'Travel Habits',
      'Your frequency, style, and companions',
      Icons.luggage_outlined,
      AppColors.green,
    ),
    (
      'Settings',
      'Data use and privacy',
      Icons.settings_outlined,
      AppColors.rose,
    ),
    (
      'Regional Progress',
      'Visited districts across all provinces',
      Icons.explore_outlined,
      AppColors.blue,
    ),
  ];

  late final _profile = widget.watchProfileName?.call();
  late var _visits =
      widget.watchJourneyVisits == null && widget.watchVisited != null
      ? _journeyVisitedIds.stream
      : widget.watchVisited?.call();
  int _tab = 0;

  void _message(String title, [String message = 'Coming Soon']) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _push(WidgetBuilder builder) {
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: builder));
  }

  Future<void> _explore() async {
    final open = widget.onExploreDistricts;
    if (open == null) {
      _message('Explore Districts', 'The district explorer is unavailable.');
      return;
    }
    final previous = _tab;
    setState(() => _tab = 1);
    await open();
    if (mounted) setState(() => _tab = previous);
  }

  void _explorePlaces({String title = 'Explore Places'}) {
    final districts = widget.watchDistricts?.call();
    _push(
      (_) => Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(title: Text(title)),
        body: SafeArea(
          child: SingleChildScrollView(
            child: DashboardDestinations(
              browse: true,
              districts: districts,
              onOpen: widget.onOpenDistrict,
            ),
          ),
        ),
      ),
    );
  }

  FirebaseFirestore? get _firestore {
    final injected = widget.firestore;
    if (injected != null) return injected;
    final auth = _sessionAuth;
    return auth == null ? null : FirebaseFirestore.instanceFor(app: auth.app);
  }

  PersonalTravelService? _personalTravel() {
    final auth = _sessionAuth;
    if (auth == null) return null;
    return PersonalTravelService(
      auth: auth,
      firestore: _firestore,
      photoStorage: FirebasePhotoStorage(
        storage: FirebaseStorage.instanceFor(app: auth.app),
      ),
    );
  }

  TravelHabitsService? _travelHabits() {
    final auth = _sessionAuth;
    if (auth == null) return null;
    return FirestoreTravelHabitsService(auth: auth, firestore: _firestore);
  }

  TravelInterestService? _travelInterests() {
    final auth = _sessionAuth;
    if (auth == null) return null;
    return FirestoreTravelInterestService(auth: auth, firestore: _firestore!);
  }

  SettingsScreen _settings() => SettingsScreen(
    travelHabits: _travelHabits(),
    travelInterests: _travelInterests(),
  );

  void _openFeature(int index) {
    switch (index) {
      case 0:
        _explorePlaces();
      case 1:
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Explore Culture')),
              body: ExploreCultureScreen(
                watchDistricts: widget.watchDistricts,
                loadCulturalInfo: widget.loadCulturalInfo,
                onOpenDistrict: widget.onOpenDistrict,
              ),
            ),
          ),
        );
      case 2:
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => RecommendationsScreen(
              watchRanked: _recommendationWatch,
              watchSetupComplete: widget.watchVisitedDistrictSetupComplete,
              onFinishSetup: widget.onVisitedDistrictSetup,
              loadPreferences: widget.loadRecommendationPreferences,
              watchPreferences:
                  widget.loadRecommendationPreferences != null ||
                      _watchSavedPreferences == null
                  ? null
                  : () => _watchSavedPreferences().map(
                      (saved) => saved.recommendations,
                    ),
              onOpenDistrict: widget.onOpenDistrict,
              loadCulturalInfo: widget.loadCulturalInfo,
            ),
          ),
        );
      case 3:
        Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => JourneyDnaScreen(
              service: _journeyDna,
              explanationService: widget.journeyDnaExplanationService,
              watchStoredScores:
                  widget.watchStoredDnaScores ??
                  () => TravelInsightsService(
                    auth: _sessionAuth,
                    firestore: _firestore,
                  ).watchSaved().map((insights) => insights?.dnaScores),
            ),
          ),
        );
      case 4:
        _push(
          (_) => JourneyInsightsScreen(
            initialIndex: 1,
            onAddVisitedDistricts: () =>
                _push((_) => VisitsScreen(service: _personalTravel())),
            service: TravelInsightsService(
              personal: _personalTravel(),
              auth: _sessionAuth,
              firestore: _firestore,
            ),
          ),
        );
      case 5:
        _beginYatra();
      case 6:
        setState(() => _tab = 5);
      case 7:
        _push((_) => VisitsScreen(service: _personalTravel()));
      case 8:
        if (widget.onExploreDistricts != null) {
          widget.onExploreDistricts!();
        } else {
          _push(
            (_) => DistrictMapScreen(
              visitsService: FirestoreDistrictVisitsService(
                auth: _sessionAuth,
                firestore: _firestore,
              ),
              watchDistricts: widget.watchDistricts,
            ),
          );
        }
      case 9:
        _push((_) => JournalScreen(service: _personalTravel()));
      case 10:
        _push((_) => PhotosScreen(service: _personalTravel()));
      case 11:
        _push(
          (_) => MyReviewsScreen(
            service: ReviewService(auth: _sessionAuth, firestore: _firestore),
          ),
        );
      case 12:
        _push((_) => TravelHabitsScreen(service: _travelHabits()));
      case 13:
        _push((_) => _settings());
      case 14:
        _openRegionalProgress();
      default:
        _message(_features[index].$1);
    }
  }

  void _openRegionalProgress() {
    _push(
      (_) => RegionalProgressScreen(
        service: RegionalProgressService(
          watchVisits: widget.watchJourneyVisits,
        ),
      ),
    );
  }

  /// Explicit providers retain precedence over the built-in live fallback.
  WatchRankedRecommendations? get _recommendationWatch =>
      widget.watchRankedRecommendations ??
      (widget.watchRecommendations != null && widget.watchDistricts != null
          ? _watchCatalogRecommendations
          : widget.watchDistricts != null &&
                widget.watchVisited != null &&
                _sessionAuth?.currentUser != null
          ? _watchLiveRecommendations
          : null);

  // One indexed child retains the draft across tab changes and detail routes.
  void _beginYatra() => setState(() => _tab = 3);

  /// Builds live recommendations from the current catalog and owner data.
  Stream<List<RankedRecommendation>> _watchLiveRecommendations() {
    final catalog = widget.watchDistricts!();
    final visited = widget.watchVisited!();
    final saved =
        _watchSavedPreferences?.call() ??
        Stream.value(SavedTravelPreferences.fromMap(null));
    return _combineRecommendations(catalog, visited, saved);
  }

  /// Preserves the established injected ID order and stream lifecycle.
  Stream<List<RankedRecommendation>> _watchCatalogRecommendations() {
    final ids = widget.watchRecommendations!();
    final catalog = widget.watchDistricts!();
    return Stream.multi((output) {
      Set<String>? order;
      Map<String, DistrictModel>? records;
      var completed = 0;
      void finish() {
        if (++completed == 2) output.close();
      }

      void emit() {
        if (order == null || records == null) return;
        output.add([
          for (final id in order!)
            if (records![id] case final district?)
              RankedRecommendation(district: district),
        ]);
      }

      final idSubscription = ids.listen(
        (value) {
          order = value;
          emit();
        },
        onError: output.addError,
        onDone: () {
          order ??= const {};
          emit();
          finish();
        },
      );
      final catalogSubscription = catalog.listen(
        (value) {
          records = {for (final item in value) item.id: item};
          emit();
        },
        onError: output.addError,
        onDone: () {
          records ??= const {};
          emit();
          finish();
        },
      );
      output.onCancel = () async =>
          Future.wait([idSubscription.cancel(), catalogSubscription.cancel()]);
    });
  }

  Stream<List<RankedRecommendation>> _combineRecommendations(
    Stream<List<DistrictModel>> catalog,
    Stream<Set<String>> visited,
    Stream<SavedTravelPreferences> saved,
  ) {
    return Stream.multi((output) {
      Set<String>? visitedIds;
      Map<String, DistrictModel>? districts;
      var preferences = SavedTravelPreferences.fromMap(null);
      var hasPreferences = _watchSavedPreferences == null;
      void emit() {
        final records = districts;
        if (records == null || visitedIds == null || !hasPreferences) return;
        final visits = {
          ...visitedIds!,
          ...preferences.journeyDna.completedDistrictIds,
        };
        output.add(
          _liveRecommendationProvider.rank(
            districts: records.values.toList(),
            visitedDistrictIds: visits,
            preferences: preferences.recommendations,
            journeyDna: _journeyDna.result,
            gapAnalysis: _gapAnalysis(records, visits),
          ),
        );
      }

      final visitedSubscription = visited.listen((value) {
        visitedIds = value;
        emit();
      }, onError: output.addError);
      final districtSubscription = catalog.listen((value) {
        districts = {for (final district in value) district.id: district};
        emit();
      }, onError: output.addError);
      final preferenceSubscription = saved.listen((value) {
        preferences = value;
        hasPreferences = true;
        emit();
      }, onError: output.addError);
      void refreshDna() => emit();
      _journeyDna.addListener(refreshDna);
      output.onCancel = () async {
        _journeyDna.removeListener(refreshDna);
        await Future.wait([
          visitedSubscription.cancel(),
          districtSubscription.cancel(),
          preferenceSubscription.cancel(),
        ]);
      };
    });
  }

  /// Derives the same coverage gap shown in Journey Insights from the live
  /// catalog and the owner's visited districts.
  GapAnalysisModel _gapAnalysis(
    Map<String, DistrictModel> records,
    Set<String> visitedIds,
  ) {
    final visited = records.values
        .where((district) => visitedIds.contains(district.id))
        .toList(growable: false);
    final covered = <String>{
      for (final district in visited) ...district.experienceTypes,
    };
    final target = records.length;
    return GapAnalysisModel(
      visitedDistricts: visited.length,
      targetDistricts: target,
      unvisitedDistricts:
          records.values
              .where((district) => !visitedIds.contains(district.id))
              .map((district) => district.name)
              .toList(growable: false)
            ..sort(),
      missingExperienceTypes: journeyExperienceTypes
          .where((type) => !covered.contains(type))
          .toList(growable: false),
      coveragePercent: target == 0
          ? 0
          : ((visited.length / target) * 100).round(),
    );
  }

  void _directory() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(title: const Text('Explore MyYatra')),
          body: SafeArea(
            child: ListView(
              children: [
                for (final (index, feature) in _features.indexed)
                  ListTile(
                    leading: Icon(
                      feature.$3,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    title: Text(feature.$1),
                    subtitle: Text(feature.$2),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(routeContext);
                      _openFeature(index);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _editProfile() {
    final open = widget.onOpenProfile;
    if (open != null) {
      open();
    } else {
      _message('Edit Profile');
    }
  }

  void _openPreferences() {
    final habits = _travelHabits();
    _push(
      (context) => PreferencesScreen(
        service: habits,
        onEdit: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => TravelHabitsScreen(service: habits),
          ),
        ),
      ),
    );
  }

  // Subscribe only while Profile is visible. The editor saves to Firestore
  // first, and updates the Auth photo as a secondary copy.
  late final _passportPhoto = _watchPassportPhoto();

  Stream<String?>? _watchPassportPhoto() {
    final user = _sessionAuth?.currentUser;
    if (user == null || widget.watchProfileName == null) return null;
    final uid = user.uid;
    return _firestore!.doc('users/$uid').snapshots().map((doc) {
      if (_sessionAuth?.currentUser?.uid != uid) return null;
      final data = doc.data();
      return data == null
          ? null
          : UserProfile.fromFirestore(uid, data).photoUrl;
    });
  }

  Widget _passport(String name, AsyncSnapshot<Set<String>> visits) {
    if (_tab != 4) return const SizedBox.shrink();
    final count = visits.data
        ?.where((id) => NepalDistrictDirectory.byId(id) != null)
        .length;
    return StreamBuilder<String?>(
      stream: _passportPhoto,
      builder: (context, photo) => ListenableBuilder(
        listenable: _journeyDna,
        builder: (context, _) => TravelPassport(
          name: name,
          photoUrl:
              photo.data ??
              (widget.watchProfileName == null
                  ? null
                  : _sessionAuth?.currentUser?.photoURL),
          travelerType:
              _journeyDna.travelerType ??
              (_journeyDna.hasError
                  ? 'Journey DNA unavailable'
                  : _journeyDna.result == null
                  ? 'Calculating Journey DNA...'
                  : 'Add visits or preferences to reveal your traveler type.'),
          preferencesOnly:
              _journeyDna.result?.basis == JourneyDnaBasis.preferencesOnly,
          progress: count != null
              ? '$count / ${NepalDistrictDirectory.districts.length} districts visited'
              : visits.connectionState == ConnectionState.waiting
              ? 'Loading districts...'
              : 'Travel history unavailable',
          onEdit: _editProfile,
          onHistory: () => setState(() => _tab = 2),
          onFavourites: () => _openFeature(6),
          onTravelerType: () => _openFeature(3),
          onSetup: widget.onVisitedDistrictSetup,
          onPreferences: _openPreferences,
          onSettings: () => _push((_) => _settings()),
          onPrivacy: () => showPrivacyPolicy(context),
          onRefresh: widget.onRefreshAuthorization,
          onSignOut: widget.onSignOut,
        ),
      ),
    );
  }

  List<Widget> _drawerActions() {
    void action(VoidCallback callback) {
      Navigator.of(context).pop();
      callback();
    }

    return [
      ListTile(
        leading: const Icon(Icons.account_circle_outlined),
        title: const Text('My Profile'),
        onTap: () => action(() => setState(() => _tab = 4)),
      ),
      ListTile(
        leading: const Icon(Icons.edit_outlined),
        title: const Text('Edit Profile'),
        onTap: () => action(_editProfile),
      ),
      ListTile(
        leading: const Icon(Icons.bar_chart),
        title: const Text('Travel History'),
        onTap: () => action(() => setState(() => _tab = 2)),
      ),
      if (widget.onVisitedDistrictSetup case final setup?)
        ListTile(
          leading: const Icon(Icons.pin_drop_outlined),
          title: const Text('Set Up Visited Districts'),
          onTap: () => action(setup),
        ),
      ListTile(
        leading: const Icon(Icons.bookmark_border),
        title: const Text('Favourites'),
        onTap: () => action(() => _openFeature(6)),
      ),
      ListTile(
        leading: const Icon(Icons.settings_outlined),
        title: const Text('Settings'),
        onTap: () => action(() => _push((_) => _settings())),
      ),
      ListTile(
        leading: const Icon(Icons.privacy_tip_outlined),
        title: const Text('Privacy Policy'),
        onTap: () => action(() => showPrivacyPolicy(context)),
      ),
      if (widget.onRefreshAuthorization case final refresh?)
        ListTile(
          leading: const Icon(Icons.refresh),
          title: const Text('Refresh authorization'),
          onTap: () => action(refresh),
        ),
      ListTile(
        leading: Icon(
          Icons.logout,
          color: Theme.of(context).colorScheme.primary,
        ),
        title: const Text('Sign out'),
        onTap: () => action(widget.onSignOut),
      ),
    ];
  }

  Widget _journey(AsyncSnapshot<Set<String>> visits) {
    final ids = visits.data ?? const <String>{};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DashboardSectionHeading(title: 'My Journey'),
        const SizedBox(height: AppSpace.gap),
        _statistics(visits),
        if (widget.onVisitedDistrictSetup case final setup?)
          TextButton.icon(
            onPressed: setup,
            icon: const Icon(Icons.pin_drop_outlined),
            label: const Text('Set Up Visited Districts'),
          ),
        if (visits.hasData && ids.isEmpty)
          const ListTile(
            title: Text('Your visited districts will appear here.'),
          ),
        for (final district in NepalDistrictDirectory.districts)
          if (ids.contains(district.id))
            ListTile(
              leading: Icon(
                Icons.check_circle_outline,
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(district.name),
              subtitle: Text(district.province),
            ),
      ],
    );
  }

  void _retryVisits() {
    if (widget.watchJourneyVisits == null) {
      _journeyDna.retry();
    } else {
      setState(() => _visits = widget.watchVisited!.call());
    }
  }

  Widget _statistics(AsyncSnapshot<Set<String>> visits) {
    return TravelStatisticsCard(
      visits: visits,
      onRetry: widget.watchVisited == null ? null : _retryVisits,
    );
  }

  Widget _home(
    String name,
    bool loadingName,
    AsyncSnapshot<Set<String>> visits,
  ) {
    return ListView(
      key: const PageStorageKey('dashboard-home'),
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        PaperDashboardHeader(
          name: name,
          loading: loadingName,
          onNotifications: () =>
              _message('Notifications', 'No notifications to show.'),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PaperJourneyCard(
                visits: visits,
                total: NepalDistrictDirectory.districts.length,
                count:
                    visits.data
                        ?.where((id) => NepalDistrictDirectory.byId(id) != null)
                        .length ??
                    0,
                onTap: () => setState(() => _tab = 2),
              ),
              if (visits.hasError && widget.watchVisited != null)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _retryVisits,
                    child: const Text('Retry'),
                  ),
                ),
              const SizedBox(height: 22),
              ListenableBuilder(
                listenable: _journeyDna,
                builder: (context, child) => PaperTravelStyleCard(
                  travelerType: _journeyDna.travelerType,
                  result: _journeyDna.result,
                  hasError: _journeyDna.hasError,
                  onTap: () => _openFeature(3),
                  key: const Key('dashboard-travel-style'),
                ),
              ),
              const SizedBox(height: 22),
              PaperExploreSection(
                onBegin: _beginYatra,
                onRecommendations: () => _openFeature(2),
                onDistricts: _explore,
                onExplorationGaps: () => _openFeature(4),
                onSeeAll: _directory,
              ),
            ],
          ),
        ),
      ],
    );
  }

  String? _name(String? value) {
    final name = value?.trim();
    return name == null || name.isEmpty || name.contains('@') ? null : name;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: _profile,
      builder: (context, profile) {
        final name =
            _name(profile.data) ?? _name(widget.authDisplayName) ?? 'Traveller';
        return StreamBuilder<Set<String>>(
          stream: _visits,
          builder: (context, visits) => PopScope(
            canPop: _tab == 0 || _tab == 1,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && _tab > 1) setState(() => _tab = 0);
            },
            child: Scaffold(
              backgroundColor: Theme.of(context).scaffoldBackgroundColor,
              drawer: Drawer(
                backgroundColor: Theme.of(context).scaffoldBackgroundColor,
                child: SafeArea(
                  child: ListView(
                    children: [
                      const Center(
                        child: MyYatraLogo(size: MyYatraLogoSize.medium),
                      ),
                      ListTile(
                        leading: const Icon(Icons.landscape_outlined),
                        title: const Text('Explore Places'),
                        onTap: () {
                          Navigator.of(context).pop();
                          _explorePlaces();
                        },
                      ),
                      ..._drawerActions(),
                    ],
                  ),
                ),
              ),
              body: SafeArea(
                bottom: false,
                child: IndexedStack(
                  index: _tab == 1 ? 0 : _tab,
                  children: [
                    _home(
                      name,
                      profile.connectionState == ConnectionState.waiting &&
                          _name(widget.authDisplayName) == null,
                      visits,
                    ),
                    const SizedBox.shrink(),
                    _journey(visits),
                    YatraPlannerScreen(
                      watchRanked: _recommendationWatch,
                      onOpenDistrict: widget.onOpenDistrict,
                      onBack: () => setState(() => _tab = 0),
                      habitsService: _travelHabits(),
                      saveTrip: _sessionAuth == null
                          ? null
                          : (trip) => _personalTravel()!.addTrip(trip),
                    ),
                    _passport(name, visits),
                    Center(
                      child: ListTile(
                        leading: Icon(
                          Icons.bookmark_outline,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        title: Text('Saved Places'),
                        subtitle: Text('Saved places are not available yet.'),
                      ),
                    ),
                  ],
                ),
              ),
              bottomNavigationBar: DashboardNavigation(
                selected: switch (_tab) {
                  1 => 1,
                  3 => 2,
                  5 => 3,
                  4 => 4,
                  _ => 0,
                },
                onSelected: (index) {
                  if (index == 1) {
                    _explorePlaces();
                  } else {
                    const tabs = [0, 1, 3, 5, 4];
                    setState(() => _tab = tabs[index]);
                  }
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
