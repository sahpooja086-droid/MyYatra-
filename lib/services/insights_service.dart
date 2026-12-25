import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../data/data_use_inputs.dart';
import '../models/district_model.dart';
import '../models/journal_entry_model.dart';
import '../models/journey_models.dart';
import '../models/photo_model.dart';
import '../models/place_model.dart';
import '../models/travel_habits_model.dart';
import '../models/visit_model.dart';
import 'personal_travel_service.dart';
import 'saved_travel_preferences.dart';
import '../models/journey_dna.dart';
import 'gap_summary_service.dart';

/// Everything derived from the user's own data, together in one snapshot.
class TravelInsights {
  const TravelInsights({
    required this.dna,
    required this.gapAnalysis,
    required this.recommendations,
    this.dnaScores = const {},
    this.updatedAt,
  });

  final JourneyDnaModel dna;
  final GapAnalysisModel gapAnalysis;
  final List<RecommendationModel> recommendations;

  /// Points per experience category, used by the DNA chart.
  final Map<String, int> dnaScores;

  /// When this snapshot was last calculated and saved.
  final DateTime? updatedAt;

  static bool shouldReplaceScores(
    Map<String, int> existing,
    Map<String, int> calculated,
  ) =>
      calculated.values.any((score) => score > 0) ||
      !existing.values.any((score) => score > 0);

  /// The same snapshot read back from Firestore.
  factory TravelInsights.fromMap(Map<String, dynamic>? data) {
    final values = data ?? const <String, dynamic>{};
    final updatedAt = switch (values['updatedAt']) {
      Timestamp timestamp => timestamp.toDate(),
      DateTime dateTime => dateTime,
      _ => null,
    };
    return TravelInsights(
      dna: JourneyDnaModel(
        traits: _stringList(values['traits']),
        summary: values['dnaSummary'] is String
            ? values['dnaSummary'] as String
            : '',
        updatedAt: updatedAt,
      ),
      gapAnalysis: GapAnalysisModel(
        visitedDistricts: values['gapVisited'] is int
            ? values['gapVisited'] as int
            : 0,
        targetDistricts: values['gapTarget'] is int
            ? values['gapTarget'] as int
            : 0,
        unvisitedDistricts: _stringList(values['gapUnvisited']),
        missingExperienceTypes: _stringList(values['gapMissingTypes']),
        coveragePercent: values['gapCoverage'] is int
            ? values['gapCoverage'] as int
            : 0,
        experienceVisitCounts: _optionalScoreMap(values['gapExperienceCounts']),
        recordedVisits: values['gapRecordedVisits'] is int
            ? values['gapRecordedVisits'] as int
            : null,
        lowVisitThreshold: values['gapLowVisitThreshold'] is int
            ? values['gapLowVisitThreshold'] as int
            : 2,
      ),
      recommendations: [
        for (final raw
            in values['recommendations'] is List
                ? values['recommendations'] as List
                : const [])
          if (raw is Map)
            RecommendationModel(
              title: raw['title'] is String ? raw['title'] as String : '',
              reason: raw['reason'] is String ? raw['reason'] as String : '',
              districtId: raw['districtId'] is String
                  ? raw['districtId'] as String
                  : '',
              experienceType: raw['experienceType'] is String
                  ? raw['experienceType'] as String
                  : '',
              placeId: raw['placeId'] is String
                  ? raw['placeId'] as String
                  : null,
            ),
      ],
      dnaScores: _scoreMap(values['dnaScores']),
      updatedAt: updatedAt,
    );
  }

  Map<String, dynamic> toFirestore() {
    return {
      'traits': dna.traits,
      'dnaSummary': dna.summary,
      'dnaScores': dnaScores,
      'gapVisited': gapAnalysis.visitedDistricts,
      'gapTarget': gapAnalysis.targetDistricts,
      'gapUnvisited': gapAnalysis.unvisitedDistricts,
      'gapMissingTypes': gapAnalysis.missingExperienceTypes,
      'gapCoverage': gapAnalysis.coveragePercent,
      if (gapAnalysis.experienceVisitCounts != null)
        'gapExperienceCounts': gapAnalysis.experienceVisitCounts,
      if (gapAnalysis.recordedVisits != null)
        'gapRecordedVisits': gapAnalysis.recordedVisits,
      'gapLowVisitThreshold': gapAnalysis.lowVisitThreshold,
      'recommendations': [
        for (final idea in recommendations)
          {
            'title': idea.title,
            'reason': idea.reason,
            'districtId': idea.districtId,
            'experienceType': idea.experienceType,
            if (idea.placeId != null) 'placeId': idea.placeId,
          },
      ],
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  static List<String> _stringList(Object? value) {
    if (value is! List) return const [];
    return value.whereType<String>().toList(growable: false);
  }

  static Map<String, int> _scoreMap(Object? raw) {
    if (raw is! Map) return const {};
    final scores = <String, int>{};
    for (final entry in raw.entries) {
      if (entry.value is! int) continue;
      final key = entry.key.toString();
      final normalized = key.trim().toLowerCase();
      if (normalized == 'historical' || normalized == 'religious/spiritual') {
        continue;
      }
      scores[_canonicalScoreCategory(key)] = entry.value as int;
    }
    for (final entry in raw.entries) {
      if (entry.value is! int) continue;
      final key = entry.key.toString();
      if (key.trim().toLowerCase() == 'historical' ||
          key.trim().toLowerCase() == 'religious/spiritual') {
        scores[_canonicalScoreCategory(key)] = entry.value as int;
      }
    }
    return Map.unmodifiable(scores);
  }

  static Map<String, int>? _optionalScoreMap(Object? raw) =>
      raw is Map ? _scoreMap(raw) : null;

  static String _canonicalScoreCategory(String category) =>
      switch (category.trim().toLowerCase()) {
        'history' || 'historical' => 'Historical',
        'spiritual' ||
        'religious / spiritual' ||
        'religious/spiritual' => 'Religious/Spiritual',
        _ => category,
      };
}

/// Builds Journey DNA, gap analysis, and recommendations from private user
/// records plus public district/place information.
class TravelInsightsService {
  static const _queryTimeout = Duration(seconds: 20);
  factory TravelInsightsService({
    PersonalTravelService? personal,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    GapSummaryService? gapSummaries,
  }) {
    final session =
        auth ??
        (firestore == null
            ? FirebaseAuth.instance
            : FirebaseAuth.instanceFor(app: firestore.app));
    final db = firestore ?? FirebaseFirestore.instanceFor(app: session.app);
    if (session.app.name != db.app.name ||
        session.app.options.projectId != db.app.options.projectId) {
      throw ArgumentError(
        'Insights require the same Firebase app for Auth and Firestore.',
      );
    }
    return TravelInsightsService._(
      personal ?? PersonalTravelService(auth: session, firestore: db),
      db,
      session,
      gapSummaries ?? const GapSummaryService(),
    );
  }

  TravelInsightsService._(
    this._personal,
    this._firestore,
    this._auth,
    this._gapSummaries,
  );
  final PersonalTravelService _personal;
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final GapSummaryService _gapSummaries;

  Future<GapSummary> explainGaps(GapAnalysisModel gaps) =>
      _gapSummaries.explain(gaps);

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw const PersonalTravelException('Please sign in again.');
    }
    return uid;
  }

  DocumentReference<Map<String, dynamic>> get _snapshotDocument =>
      _firestore.doc('users/$_uid/insights/current');

  Future<T> _readStage<T>(String stage, Future<T> Function() read) async {
    debugPrint('Journey insights: loading $stage');
    try {
      final value = await read().timeout(
        _queryTimeout,
        onTimeout: () => throw TimeoutException(
          'Journey insights $stage timed out. Please retry.',
          _queryTimeout,
        ),
      );
      debugPrint('Journey insights: loaded $stage');
      return value;
    } on Object catch (error, stackTrace) {
      final detail = error is FirebaseException
          ? 'Firebase error code ${error.code}'
          : error is TimeoutException
          ? 'request timed out'
          : error.runtimeType.toString();
      debugPrint('Journey insights: $stage failed ($detail)');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }

  /// Reads the last saved snapshot straight from the server so a reopened page
  /// never shows cached or outdated results.
  Future<TravelInsights?> loadSaved() async {
    final snapshot = await _readStage(
      'saved snapshot',
      () => _snapshotDocument.get(const GetOptions(source: Source.server)),
    );
    if (!snapshot.exists) return null;
    return TravelInsights.fromMap(snapshot.data());
  }

  /// Streams the persisted owner snapshot so the insights view follows
  /// Firestore updates without substituting a locally computed result.
  Stream<TravelInsights?> watchSaved() {
    try {
      return _snapshotDocument
          .snapshots()
          .map((snapshot) {
            if (!snapshot.exists) {
              debugPrint('Journey insights: saved snapshot is absent');
              return null;
            }
            return TravelInsights.fromMap(snapshot.data());
          })
          .transform(
            StreamTransformer<TravelInsights?, TravelInsights?>.fromHandlers(
              handleError: (error, stackTrace, sink) {
                final detail = error is FirebaseException
                    ? 'Firebase error code ${error.code}'
                    : error.runtimeType.toString();
                debugPrint('Journey insights: saved stream failed ($detail)');
                debugPrintStack(stackTrace: stackTrace);
                sink.addError(error, stackTrace);
              },
            ),
          );
    } on Object catch (error, stackTrace) {
      return Stream<TravelInsights?>.error(error, stackTrace);
    }
  }

  /// Rebuilds DNA and gaps from the latest saved user data and persists the
  /// result with a fresh timestamp.
  Future<TravelInsights> recalculate() async {
    final owner = _uid;
    final insights = await build();
    if (owner != _uid) {
      throw const PersonalTravelException('The signed-in user changed.');
    }
    final saved = TravelInsights(
      dna: insights.dna,
      gapAnalysis: insights.gapAnalysis,
      recommendations: insights.recommendations,
      dnaScores: insights.dnaScores,
      updatedAt: DateTime.now(),
    );
    if (!saved.dnaScores.values.any((score) => score > 0)) {
      final existingSnapshot = await _readStage(
        'existing saved snapshot',
        () => _snapshotDocument.get(const GetOptions(source: Source.server)),
      );
      if (existingSnapshot.exists) {
        final existing = TravelInsights.fromMap(existingSnapshot.data());
        if (!TravelInsights.shouldReplaceScores(
          existing.dnaScores,
          saved.dnaScores,
        )) {
          return existing;
        }
      }
    }
    await _readStage(
      'saving calculated insights',
      () => _snapshotDocument.set(saved.toFirestore()),
    );
    return saved;
  }

  Future<TravelInsights> build({bool saveDna = false}) async {
    final owner = _uid;
    final preferences = await _readStage(
      'travel preferences',
      () => FirestoreSavedTravelPreferences(_auth, owner).watch().first,
    );
    final visits = await _readStage(
      'private visits',
      () => _personal.getVisitsOnce(serverOnly: true),
    );
    debugPrint('Journey insights: private visits returned ${visits.length}');
    final journal = await _readStage(
      'private journal entries',
      () => _personal.getJournalEntriesOnce(serverOnly: true),
    );
    final photos = await _readStage(
      'private photos',
      () => _personal.getPhotosOnce(serverOnly: true),
    );
    final districtsSnapshot = await _readStage(
      'public districts catalog',
      () => _firestore
          .collection('districts')
          .get(const GetOptions(source: Source.server)),
    );
    final placesSnapshot = await _readStage(
      'public places catalog',
      () => _firestore
          .collection('places')
          .get(const GetOptions(source: Source.server)),
    );
    debugPrint(
      'Journey insights: public catalogs returned '
      '${districtsSnapshot.docs.length} districts and '
      '${placesSnapshot.docs.length} places',
    );
    final districts = districtsSnapshot.docs
        .map(DistrictModel.fromFirestore)
        .toList(growable: false);
    final places = placesSnapshot.docs
        .map(PlaceModel.fromFirestore)
        .toList(growable: false);

    if (owner != _uid) {
      throw const PersonalTravelException('The signed-in user changed.');
    }
    final insights = compute(
      visits: visits,
      journal: journal,
      photos: photos,
      districts: districts,
      places: places,
      resolvedPreferences: preferences.journeyDna,
      calculatedAt: DateTime.now(),
    );
    if (saveDna) {
      await _personal.saveJourneyDna(insights.dna);
    }
    return insights;
  }

  /// Pure computation, so behaviour can be tested without Firestore.
  static TravelInsights compute({
    required List<VisitModel> visits,
    required List<JournalEntryModel> journal,
    required List<PhotoModel> photos,
    required List<DistrictModel> districts,
    required List<PlaceModel> places,
    TravelHabitsModel? preferences,
    JourneyDnaPreferences? resolvedPreferences,
    DateTime? calculatedAt,
    int lowExperienceVisitThreshold = 2,
  }) {
    final districtById = {
      for (final district in districts) district.id: district,
    };
    final resolved =
        resolvedPreferences ??
        SavedTravelPreferences.fromMap(preferences?.toFirestore()).journeyDna;
    final scores = JourneyDna.score(
      preferences: resolved,
      visits: visits,
      districts: districts,
      places: places,
    ).scores;
    // Preserve journal, rating and photo evidence for suggestions separately
    // so the DNA chart uses exactly the dashboard's six scoring categories.
    final suggestionScores = {...scores, 'Photography': 0};

    void addKeywordScores(String text, int weight) {
      final lower = text.toLowerCase();
      for (final entry in _keywords.entries) {
        for (final keyword in entry.value) {
          if (lower.contains(keyword)) {
            suggestionScores[entry.key] = suggestionScores[entry.key]! + weight;
          }
        }
      }
    }

    final visitedDistrictIds = {...resolved.completedDistrictIds};
    for (final visit in visits) {
      if (visit.districtId.isNotEmpty) visitedDistrictIds.add(visit.districtId);
      final district = districtById[visit.districtId];
      if ((visit.rating ?? 0) >= 4) {
        for (final type in district?.experienceTypes ?? const <String>[]) {
          if (suggestionScores.containsKey(type)) {
            suggestionScores[type] = suggestionScores[type]! + 1;
          }
        }
      }
      addKeywordScores('${visit.placeName} ${visit.notes}', 1);
    }

    for (final entry in journal) {
      if (entry.districtId.isNotEmpty) {
        visitedDistrictIds.add(entry.districtId);
      }
      addKeywordScores('${entry.title} ${entry.body}', 1);
    }

    for (final photo in photos) {
      if (photo.districtId.isNotEmpty) {
        visitedDistrictIds.add(photo.districtId);
      }
      addKeywordScores(photo.caption, 1);
    }

    final rankedTypes =
        journeyExperienceTypes.where((type) => scores[type]! > 0).toList()
          ..sort((a, b) => scores[b]!.compareTo(scores[a]!));
    final traits = rankedTypes.take(3).toList(growable: false);

    final summary = _summaryFor(
      traits,
      visits.length,
      journal.length,
      photos.length,
    );
    final dna = JourneyDnaModel(traits: traits, summary: summary);

    final sortedDistricts = [...districts]
      ..sort((a, b) => a.name.compareTo(b.name));
    final unvisitedDistricts = sortedDistricts
        .where((district) => !visitedDistrictIds.contains(district.id))
        .map((district) => district.name)
        .toList(growable: false);
    final targetDistricts = sortedDistricts.length;
    final visitedDistricts = sortedDistricts
        .where((district) => visitedDistrictIds.contains(district.id))
        .length;
    final coveredTypes = <String>{
      for (final district in sortedDistricts)
        if (visitedDistrictIds.contains(district.id))
          ...district.experienceTypes,
    };
    final missingExperienceTypes = journeyExperienceTypes
        .where((type) => !coveredTypes.contains(type))
        .toList(growable: false);
    final coveragePercent = targetDistricts == 0
        ? 0
        : ((visitedDistricts / targetDistricts) * 100).round();

    final gap = GapAnalysisModel(
      visitedDistricts: visitedDistricts,
      targetDistricts: targetDistricts,
      unvisitedDistricts: unvisitedDistricts,
      missingExperienceTypes: missingExperienceTypes,
      coveragePercent: coveragePercent,
      experienceVisitCounts: _experienceVisitCounts(visits, places),
      recordedVisits: visits.map((visit) => visit.id).toSet().length,
      lowVisitThreshold: lowExperienceVisitThreshold < 0
          ? 0
          : lowExperienceVisitThreshold,
    );

    final suggestionTraits =
        suggestionScores.keys
            .where((key) => suggestionScores[key]! > 0)
            .toList()
          ..sort(
            (a, b) => suggestionScores[b]!.compareTo(suggestionScores[a]!),
          );
    final recommendations = _recommendations(
      traits: suggestionTraits.take(3).toList(),
      missingExperienceTypes: missingExperienceTypes,
      unvisited: sortedDistricts
          .where((district) => !visitedDistrictIds.contains(district.id))
          .toList(growable: false),
      places: places,
    );

    return TravelInsights(
      dna: dna,
      gapAnalysis: gap,
      recommendations: recommendations,
      dnaScores: Map<String, int>.unmodifiable(scores),
      updatedAt: calculatedAt,
    );
  }

  static Map<String, int> _experienceVisitCounts(
    List<VisitModel> visits,
    List<PlaceModel> places,
  ) {
    final placeById = {for (final place in places) place.id: place};
    final visitsById = <String, Set<String>>{};
    for (final visit in visits) {
      final categories = <String>{};
      final place = placeById[visit.placeId];
      if (place != null) {
        final category = _canonicalExperienceCategory(place.category);
        if (category != null) categories.add(category);
      }
      for (final activity in visit.activityTypes) {
        final category = _canonicalExperienceCategory(activity);
        if (category != null) categories.add(category);
      }
      visitsById.putIfAbsent(visit.id, () => <String>{}).addAll(categories);
    }
    return Map.unmodifiable({
      for (final category in journeyExperienceTypes)
        category: visitsById.values
            .where((types) => types.contains(category))
            .length,
    });
  }

  static String? _canonicalExperienceCategory(String value) {
    final normalized = value.trim().toLowerCase().replaceAll(' ', '');
    return switch (normalized) {
      'nature' => 'Nature',
      'adventure' => 'Adventure',
      'culture' || 'cultural' => 'Culture',
      'food' => 'Food',
      'history' || 'historical' => 'Historical',
      'spiritual' || 'religious/spiritual' => 'Religious/Spiritual',
      _ => null,
    };
  }

  static String _summaryFor(
    List<String> traits,
    int visitCount,
    int journalCount,
    int photoCount,
  ) {
    if (visitCount == 0 && journalCount == 0 && photoCount == 0) {
      if (traits.isNotEmpty) {
        return 'Your current preferences and completed journeys point to ${_joinTraits(traits)}.';
      }
      return 'Add a visit, journal entry, or photo to start forming your '
          'Journey DNA.';
    }
    final focus = traits.isEmpty
        ? 'a broad mix of experiences'
        : _joinTraits(traits);
    return 'Your Journey DNA currently leans toward $focus, shaped by '
        '$visitCount ${visitCount == 1 ? 'visit' : 'visits'}, '
        '$journalCount ${journalCount == 1 ? 'journal entry' : 'journal entries'}, '
        'and $photoCount ${photoCount == 1 ? 'photo' : 'photos'}.';
  }

  static String _joinTraits(List<String> traits) {
    if (traits.length == 1) return traits.single;
    if (traits.length == 2) return '${traits[0]} and ${traits[1]}';
    return '${traits.take(traits.length - 1).join(', ')}, and ${traits.last}';
  }

  static List<RecommendationModel> _recommendations({
    required List<String> traits,
    required List<String> missingExperienceTypes,
    required List<DistrictModel> unvisited,
    required List<PlaceModel> places,
  }) {
    final results = <RecommendationModel>[];
    for (final district in unvisited) {
      final matches = district.experienceTypes
          .where((type) => traits.contains(type))
          .toList();
      final type = matches.isNotEmpty
          ? matches.first
          : district.experienceTypes.isNotEmpty
          ? district.experienceTypes.first
          : 'Nature';
      final place =
          places.where((place) => place.districtId == district.id).toList()
            ..sort((a, b) => a.name.compareTo(b.name));
      final reason = matches.isNotEmpty
          ? 'Matches your ${_joinTraits(matches)} side.'
          : missingExperienceTypes.contains(type)
          ? 'Adds the $type experiences missing from your journey.'
          : 'A new district to broaden your journey.';
      results.add(
        RecommendationModel(
          title: district.name,
          reason: reason,
          districtId: district.id,
          experienceType: type,
          placeId: place.isEmpty ? null : place.first.id,
        ),
      );
    }
    results.sort((a, b) {
      final aMatch = traits.contains(a.experienceType) ? 1 : 0;
      final bMatch = traits.contains(b.experienceType) ? 1 : 0;
      return bMatch.compareTo(aMatch);
    });
    return results.take(5).toList(growable: false);
  }

  static const Map<String, List<String>> _keywords = {
    'Nature': [
      'mountain',
      'trek',
      'trail',
      'valley',
      'lake',
      'river',
      'forest',
      'park',
      'hill',
      'waterfall',
      'wildlife',
      'sunrise',
      'sunset',
      'view',
    ],
    'Adventure': [
      'rafting',
      'hike',
      'hiking',
      'zipline',
      'bungee',
      'paragliding',
      'climb',
      'climbing',
      'adventure',
      'bike',
      'kayak',
      'camp',
      'safari',
    ],
    'Culture': [
      'temple',
      'monastery',
      'festival',
      'culture',
      'local',
      'tradition',
      'dance',
      'music',
      'ritual',
    ],
    'Historical': [
      'fort',
      'palace',
      'durbar',
      'museum',
      'heritage',
      'ancient',
      'history',
      'ruins',
    ],
    'Food': [
      'food',
      'momo',
      'dal',
      'tea',
      'cafe',
      'market',
      'cuisine',
      'eat',
      'restaurant',
    ],
    'Photography': [
      'photo',
      'photograph',
      'camera',
      'capture',
      'shot',
      'sunrise',
      'sunset',
      'view',
      'panorama',
    ],
  };
}

/// Coordinates background recalculation after a successful user-data change.
///
/// Calls made while a recalculation is already running are coalesced into a
/// single follow-up run, so rapid edits cannot pile up duplicate calculations.
class TravelProfileSync {
  TravelProfileSync._();

  static final TravelProfileSync instance = TravelProfileSync._();

  /// Test hook: replaces the Firestore-backed recalculation.
  Future<void> Function()? recalculateOverride;
  FirebaseAuth? session;

  Future<void>? _running;
  bool _again = false;
  Future<void> _settled = Future<void>.value();
  FirebaseAuth? _requestedAuth;
  FirebaseFirestore? _requestedFirestore;

  /// Requests a recalculation without blocking the caller.
  void request({FirebaseAuth? auth, FirebaseFirestore? firestore}) {
    _requestedAuth = auth ?? _requestedAuth;
    _requestedFirestore = firestore ?? _requestedFirestore;
    if (_running != null) {
      _again = true;
      return;
    }
    _settled = _run().whenComplete(() {
      _running = null;
      if (_again) {
        _again = false;
        request();
      }
    });
    _running = _settled;
  }

  /// Awaits any running recalculation so a page can show fresh results.
  Future<void> settled() => _running ?? _settled;

  /// Recalculates and propagates failures when the caller needs a confirmed
  /// refresh before reporting a preference save as complete.
  Future<TravelInsights?> refreshNow({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) async {
    while (_running != null) {
      await _running;
    }
    return _recalculate(auth: auth, firestore: firestore);
  }

  Future<TravelInsights?> _recalculate({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) async {
    final override = recalculateOverride;
    if (override != null) {
      await override();
      return null;
    } else if (auth == null && firestore == null) {
      return TravelInsightsService().recalculate();
    } else {
      final activeAuth = auth ?? FirebaseAuth.instance;
      final activeFirestore =
          firestore ?? FirebaseFirestore.instanceFor(app: activeAuth.app);
      return TravelInsightsService(
        auth: activeAuth,
        firestore: activeFirestore,
        personal: PersonalTravelService(
          auth: activeAuth,
          firestore: activeFirestore,
          photoStorage: FirebasePhotoStorage(
            storage: FirebaseStorage.instanceFor(app: activeAuth.app),
          ),
        ),
      ).recalculate();
    }
  }

  Future<void> _run() async {
    final auth = _requestedAuth;
    final firestore = _requestedFirestore;
    _requestedAuth = null;
    _requestedFirestore = null;
    try {
      final override = recalculateOverride;
      if (override != null) {
        await override();
      } else {
        final activeAuth = auth ?? session;
        if (activeAuth?.currentUser != null) {
          await TravelInsightsService(
            auth: activeAuth,
            firestore: firestore,
          ).recalculate();
        }
      }
    } catch (_) {
      // Background refresh is best-effort; the next visit retries.
    }
  }
}
