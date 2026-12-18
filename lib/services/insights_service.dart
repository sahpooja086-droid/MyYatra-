import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../data/data_use_inputs.dart';
import '../models/district_model.dart';
import '../models/journal_entry_model.dart';
import '../models/journey_models.dart';
import '../models/photo_model.dart';
import '../models/place_model.dart';
import '../models/travel_habits_model.dart';
import '../models/visit_model.dart';
import 'personal_travel_service.dart';
import 'travel_habits_service.dart';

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
      dnaScores: {
        if (values['dnaScores'] is Map)
          for (final entry in (values['dnaScores'] as Map).entries)
            if (entry.value is int) entry.key.toString(): entry.value as int,
      },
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
}

/// Builds Journey DNA, gap analysis, and recommendations from private user
/// records plus public district/place information.
class TravelInsightsService {
  TravelInsightsService({
    PersonalTravelService? personal,
    FirebaseFirestore? firestore,
    FirebaseAuth? auth,
    TravelHabitsService? habits,
  }) : _personal = personal ?? PersonalTravelService(),
       _firestore = firestore ?? FirebaseFirestore.instance,
       _auth = auth ?? FirebaseAuth.instance,
       _habits = habits ?? FirestoreTravelHabitsService();

  final PersonalTravelService _personal;
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final TravelHabitsService _habits;

  String get _uid {
    final uid = _auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) {
      throw const PersonalTravelException('Please sign in again.');
    }
    return uid;
  }

  DocumentReference<Map<String, dynamic>> get _snapshotDocument =>
      _firestore.doc('users/$_uid/insights/current');

  /// Reads the last saved snapshot straight from the server so a reopened page
  /// never shows cached or outdated results.
  Future<TravelInsights?> loadSaved() async {
    final snapshot = await _snapshotDocument.get(
      const GetOptions(source: Source.server),
    );
    if (!snapshot.exists) return null;
    return TravelInsights.fromMap(snapshot.data());
  }

  /// Rebuilds DNA and gaps from the latest saved user data and persists the
  /// result with a fresh timestamp.
  Future<TravelInsights> recalculate() async {
    final insights = await build();
    final saved = TravelInsights(
      dna: insights.dna,
      gapAnalysis: insights.gapAnalysis,
      recommendations: insights.recommendations,
      dnaScores: insights.dnaScores,
      updatedAt: DateTime.now(),
    );
    await _snapshotDocument.set(saved.toFirestore());
    return saved;
  }

  Future<TravelInsights> build({bool saveDna = false}) async {
    TravelHabitsModel? preferences;
    try {
      preferences = await _habits.load();
    } catch (_) {
      // Preferences are optional; the rest of the insight inputs still work.
    }
    final visits = await _personal.getVisitsOnce();
    final journal = await _personal.getJournalEntriesOnce();
    final photos = await _personal.getPhotosOnce();
    final districtsSnapshot = await _firestore.collection('districts').get();
    final placesSnapshot = await _firestore.collection('places').get();
    final districts = districtsSnapshot.docs
        .map(DistrictModel.fromFirestore)
        .toList(growable: false);
    final places = placesSnapshot.docs
        .map(PlaceModel.fromFirestore)
        .toList(growable: false);

    final insights = compute(
      visits: visits,
      journal: journal,
      photos: photos,
      districts: districts,
      places: places,
      preferences: preferences,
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
  }) {
    final districtById = {
      for (final district in districts) district.id: district,
    };
    final scores = {for (final type in journeyExperienceTypes) type: 0};

    if (preferences != null) {
      for (final interest in preferences.interests) {
        final category = switch (interest) {
          'History' => 'Historical',
          'Religious / Spiritual' => 'Religious/Spiritual',
          _ => interest,
        };
        if (scores.containsKey(category)) {
          scores[category] = scores[category]! + 3;
        }
      }
      final style = _styleToCategory[preferences.travelStyle];
      if (style != null && scores.containsKey(style)) {
        scores[style] = scores[style]! + 2;
      }
    }

    void addKeywordScores(String text, int weight) {
      final lower = text.toLowerCase();
      for (final entry in _keywords.entries) {
        for (final keyword in entry.value) {
          if (lower.contains(keyword)) {
            scores[entry.key] = scores[entry.key]! + weight;
          }
        }
      }
    }

    final visitedDistrictIds = <String>{};
    for (final visit in visits) {
      if (visit.districtId.isNotEmpty) visitedDistrictIds.add(visit.districtId);
      final district = districtById[visit.districtId];
      if (district != null) {
        for (final type in district.experienceTypes) {
          if (scores.containsKey(type)) {
            scores[type] = scores[type]! + 3;
          }
        }
      }
      if ((visit.rating ?? 0) >= 4) {
        for (final type in district?.experienceTypes ?? const <String>[]) {
          if (scores.containsKey(type)) {
            scores[type] = scores[type]! + 1;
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
    );

    final recommendations = _recommendations(
      traits: traits,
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
    );
  }

  static String _summaryFor(
    List<String> traits,
    int visitCount,
    int journalCount,
    int photoCount,
  ) {
    if (visitCount == 0 && journalCount == 0 && photoCount == 0) {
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

  static const Map<String, String> _styleToCategory = {
    'Adventure': 'Adventure',
    'Cultural': 'Culture',
    'Historical': 'History',
    'Nature': 'Nature',
  };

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
    'History': [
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
  Future<void> refreshNow({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) async {
    while (_running != null) {
      await _running;
    }
    await _recalculate(auth: auth, firestore: firestore);
  }

  Future<void> _recalculate({
    FirebaseAuth? auth,
    FirebaseFirestore? firestore,
  }) async {
    final override = recalculateOverride;
    if (override != null) {
      await override();
    } else if (auth == null && firestore == null) {
      await TravelInsightsService().recalculate();
    } else {
      final activeAuth = auth ?? FirebaseAuth.instance;
      final activeFirestore =
          firestore ?? FirebaseFirestore.instanceFor(app: activeAuth.app);
      await TravelInsightsService(
        auth: activeAuth,
        firestore: activeFirestore,
        personal: PersonalTravelService(
          auth: activeAuth,
          firestore: activeFirestore,
          photoStorage: FirebasePhotoStorage(
            storage: FirebaseStorage.instanceFor(app: activeAuth.app),
          ),
        ),
        habits: FirestoreTravelHabitsService(
          auth: activeAuth,
          firestore: activeFirestore,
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
        await _recalculate(auth: auth, firestore: firestore);
      }
    } catch (_) {
      // Background refresh is best-effort; the next visit retries.
    }
  }
}
