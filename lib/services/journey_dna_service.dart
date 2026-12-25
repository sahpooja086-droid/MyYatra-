import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../data/nepal_district_directory.dart';
import '../models/district_model.dart';
import '../models/journey_dna.dart';
import '../models/place_model.dart';
import '../models/visit_model.dart';

class JourneyDnaSummary {
  const JourneyDnaSummary(this.travelerType, this.traits);

  static const allowedTraits = {
    'Nature',
    'Adventure',
    'Culture',
    'History',
    'Food',
    'Photography',
  };

  final String travelerType;
  final List<String> traits;

  factory JourneyDnaSummary.fromResult(JourneyDna result) {
    // Firestore uses History and has no Spiritual trait. Spiritual evidence
    // stays in the six live scores and can still determine the saved label.
    return JourneyDnaSummary(result.travelerType!, [
      for (final entry in result.scores.entries)
        if (entry.value > 0)
          if (entry.key == 'Historical')
            'History'
          else if (allowedTraits.contains(entry.key))
            entry.key,
    ]);
  }

  bool matches(Map<String, dynamic> data) {
    final stored = data['traits'];
    return data['summary'] == travelerType &&
        stored is List &&
        stored.length == traits.length &&
        stored.toSet().length == traits.length &&
        traits.every(stored.contains) &&
        data['updatedAt'] is Timestamp;
  }
}

abstract interface class JourneyDnaStore {
  bool get isCurrentOwner;
  bool get canWrite;
  Stream<bool> get ownerChanges;
  Future<String?> load();
  Future<void> save(
    JourneyDnaSummary summary, {
    required bool Function() isCurrent,
  });
}

/// Optional capability for stores that also expose when the DNA last saved.
abstract interface class JourneyDnaTimestampStore {
  Future<DateTime?> loadUpdatedAt();
}

class FirestoreJourneyDnaStore
    implements JourneyDnaStore, JourneyDnaTimestampStore {
  FirestoreJourneyDnaStore({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    required String uid,
    required bool emulatorWrites,
  }) : _auth = auth,
       _uid = uid,
       _document = firestore.doc('users/$uid/journeyDna/current'),
       canWrite =
           emulatorWrites &&
           firestore.app.options.projectId == 'demo-myyatra' &&
           firestore.settings.sslEnabled == false &&
           RegExp(r'^(127\.0\.0\.1|localhost|10\.0\.2\.2|\[::1\]|::1):8080$')
               .hasMatch(firestore.settings.host ?? '') {
    if (auth.app.name != firestore.app.name ||
        auth.app.options.projectId != firestore.app.options.projectId) {
      throw ArgumentError('Journey DNA Auth and Firestore must share an app.');
    }
  }

  final FirebaseAuth _auth;
  final String _uid;
  final DocumentReference<Map<String, dynamic>> _document;

  /// Lets the dashboard use the same Firebase app for its other owner reads.
  FirebaseAuth get sessionAuth => _auth;

  @override
  final bool canWrite;

  @override
  bool get isCurrentOwner => _auth.currentUser?.uid == _uid;

  @override
  Stream<bool> get ownerChanges =>
      _auth.authStateChanges().map((user) => user?.uid == _uid);

  @override
  Future<String?> load() async {
    if (!isCurrentOwner) return null;
    final snapshot = await _document.get(
      const GetOptions(source: Source.server),
    );
    if (!isCurrentOwner) return null;
    final summary = snapshot.data()?['summary'];
    return summary is String && summary.trim().isNotEmpty ? summary : null;
  }

  @override
  Future<DateTime?> loadUpdatedAt() async {
    if (!isCurrentOwner) return null;
    try {
      final snapshot = await _document.get(
        const GetOptions(source: Source.server),
      );
      if (!isCurrentOwner) return null;
      final value = snapshot.data()?['updatedAt'];
      return value is Timestamp ? value.toDate() : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(
    JourneyDnaSummary summary, {
    required bool Function() isCurrent,
  }) async {
    if (!canWrite || !isCurrentOwner || !isCurrent()) return;
    await _document.firestore.runTransaction<void>((transaction) async {
      if (!isCurrentOwner || !isCurrent()) return;
      final data = (await transaction.get(_document)).data();
      if (!isCurrentOwner || !isCurrent()) return;
      if (data != null && summary.matches(data)) return;
      transaction.set(_document, {
        'traits': summary.traits,
        'summary': summary.travelerType,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }
}

/// A single live calculation shared by Home and the detail route.
class JourneyDnaService extends ChangeNotifier {
  JourneyDnaService({
    this.watchVisited,
    this.watchVisits,
    this.watchDistricts,
    this.watchPlaces,
    this.preferences = const JourneyDnaPreferences(),
    this.watchPreferences,
    this.activityCategories = const [],
    this.store,
  });

  final Stream<Set<String>> Function()? watchVisited;
  final Stream<List<VisitModel>> Function()? watchVisits;
  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final Stream<List<PlaceModel>> Function()? watchPlaces;
  final JourneyDnaPreferences preferences;
  final Stream<JourneyDnaPreferences> Function()? watchPreferences;
  final Iterable<String> activityCategories;
  final JourneyDnaStore? store;

  final _subscriptions = <StreamSubscription<dynamic>>[];
  StreamSubscription<bool>? _ownerSubscription;
  int _attempt = 0;
  int _revision = 0;
  bool _disposed = false;
  bool _ownerLost = false;
  bool _started = false;
  JourneyDna? _result;
  JourneyDnaPreferences _contextPreferences = const JourneyDnaPreferences();
  List<String> _contextVisitedDistricts = const [];
  List<String> _contextVisitHighlights = const [];
  String? _savedType;
  DateTime? _lastUpdatedAt;
  bool _hasError = false;
  bool _hasSaveError = false;
  bool _resolvedLive = false;
  JourneyDnaSummary? _desired;
  Future<void> _writes = Future.value();

  bool get _active =>
      !_disposed && !_ownerLost && (store?.isCurrentOwner ?? true);
  JourneyDna? get result => _active ? _result : null;
  bool get hasError => _active && _hasError;
  bool get hasSaveError => _active && _hasSaveError;
  String? get travelerType {
    if (!_active) return null;
    final live = _result;
    return live == null ? _savedType : live.travelerType;
  }

  /// When the latest DNA result was last saved, or null if never generated.
  DateTime? get lastUpdatedAt => _active ? _lastUpdatedAt : null;

  /// Inputs that produced the current live result, for grounded explanations.
  JourneyDnaPreferences get explanationPreferences =>
      _active ? _contextPreferences : const JourneyDnaPreferences();
  List<String> get explanationVisitedDistricts =>
      _active ? _contextVisitedDistricts : const [];
  List<String> get explanationVisitHighlights =>
      _active ? _contextVisitHighlights : const [];

  void start() {
    if (_started) return;
    _started = true;
    _ownerSubscription = store?.ownerChanges.listen((isOwner) {
      if (isOwner || _disposed) return;
      _ownerLost = true;
      _savedType = null;
      _result = null;
      _stopInputs();
      notifyListeners();
    });
    retry();
  }

  void retry() {
    if (!_active) return;
    _stopInputs();
    final attempt = _attempt;
    _result = null;
    _contextPreferences = const JourneyDnaPreferences();
    _contextVisitedDistricts = const [];
    _contextVisitHighlights = const [];
    _savedType = null;
    _lastUpdatedAt = null;
    _hasError = false;
    _hasSaveError = false;
    _desired = null;

    Set<String>? ids = watchVisited == null ? const {} : null;
    List<VisitModel>? visits = watchVisits == null ? const [] : null;
    List<DistrictModel>? districts = watchDistricts == null ? const [] : null;
    List<PlaceModel>? places = watchPlaces == null ? const [] : null;
    JourneyDnaPreferences? savedPreferences = watchPreferences == null
        ? preferences
        : null;
    var visitError = false;
    var districtError = false;
    var placeError = false;
    var preferenceError = false;

    void calculate() {
      final districtIds = watchVisits == null
          ? ids
          : visits?.map((visit) => visit.districtId).toSet();
      final needsDistricts =
          (savedPreferences?.completedDistrictIds.isNotEmpty ?? false) ||
          (districtIds?.any((id) => NepalDistrictDirectory.byId(id) != null) ??
              false);
      final needsPlaces =
          visits?.any(
            (visit) =>
                NepalDistrictDirectory.byId(visit.districtId) != null &&
                !visit.isDistrictOnlyVisit &&
                visit.visitedAt != null &&
                visit.placeId.isNotEmpty,
          ) ??
          false;
      _hasError =
          visitError ||
          preferenceError ||
          (needsDistricts && districtError) ||
          (needsPlaces && placeError);
      if (_hasError ||
          savedPreferences == null ||
          districtIds == null ||
          (needsDistricts && districts == null) ||
          (needsPlaces && places == null)) {
        _result = null;
        _contextPreferences = savedPreferences ?? const JourneyDnaPreferences();
        _contextVisitedDistricts = const [];
        _contextVisitHighlights = const [];
        _queueSave(null);
      } else {
        final recordedVisits = visits ?? const <VisitModel>[];
        _result = JourneyDna.score(
          preferences: savedPreferences!,
          visitedDistrictIds: districtIds,
          visits: recordedVisits,
          districts: districts ?? const [],
          places: places ?? const [],
          activityCategories: activityCategories,
        );
        _contextPreferences = savedPreferences!;
        _contextVisitedDistricts = _districtNames(districtIds);
        _contextVisitHighlights = _visitHighlights(recordedVisits);
        _savedType = null;
        _resolvedLive = true;
        final live = _result!;
        _queueSave(
          live.travelerType == null ? null : JourneyDnaSummary.fromResult(live),
        );
      }
      notifyListeners();
    }

    void observe<T>(
      Stream<T> Function()? watch,
      void Function(T?, bool) update,
    ) {
      if (watch == null) return;
      void receive(T? value, bool error) {
        if (!_active || attempt != _attempt) return;
        update(value, error);
        calculate();
      }

      try {
        var received = false;
        _subscriptions.add(
          watch().listen(
            (value) {
              received = true;
              receive(value, false);
            },
            onError: (Object _) {
              received = true;
              receive(null, true);
            },
            onDone: () {
              if (!received) receive(null, true);
            },
          ),
        );
      } catch (_) {
        receive(null, true);
      }
    }

    if (watchVisits == null) {
      observe(watchVisited, (value, failed) {
        ids = value;
        visitError = failed;
      });
    } else {
      observe(watchVisits, (value, failed) {
        visits = value;
        visitError = failed;
      });
    }
    observe(watchDistricts, (value, failed) {
      districts = value;
      districtError = failed;
    });
    observe(watchPlaces, (value, failed) {
      places = value;
      placeError = failed;
    });
    observe(watchPreferences, (value, failed) {
      savedPreferences = value;
      preferenceError = failed;
    });
    unawaited(_loadSaved(attempt));
    calculate();
  }

  static List<String> _districtNames(Iterable<String> ids) {
    final names = <String>[];
    for (final id in ids) {
      final district = NepalDistrictDirectory.byId(id);
      if (district != null && !names.contains(district.name)) {
        names.add(district.name);
      }
    }
    return List.unmodifiable(names);
  }

  static List<String> _visitHighlights(Iterable<VisitModel> visits) {
    final labels = <String>[];
    final seen = <String>{};
    for (final visit in visits) {
      final district = NepalDistrictDirectory.byId(visit.districtId);
      if (district == null) continue;
      final recordedName = visit.districtName?.trim() ?? '';
      final districtName = recordedName.isEmpty ? district.name : recordedName;
      final placeName = visit.placeName.trim();
      final label = visit.isDistrictOnlyVisit || placeName.isEmpty
          ? districtName
          : '$placeName ($districtName)';
      if (seen.add(label.toLowerCase())) labels.add(label);
    }
    return List.unmodifiable(labels);
  }

  Future<void> _loadSaved(int attempt) async {
    try {
      final saved = await store?.load();
      final updatedAt = store is JourneyDnaTimestampStore
          ? await (store as JourneyDnaTimestampStore).loadUpdatedAt()
          : null;
      if (!_active || attempt != _attempt || _resolvedLive) {
        return;
      }
      _savedType = saved;
      _lastUpdatedAt = updatedAt;
      notifyListeners();
    } catch (_) {
      // The saved summary is optional. Live inputs own the loading/error UI.
    }
  }

  void _queueSave(JourneyDnaSummary? summary) {
    final previous = _desired;
    if (previous?.travelerType == summary?.travelerType &&
        listEquals(previous?.traits, summary?.traits)) {
      return;
    }
    _desired = summary;
    _hasSaveError = false;
    final revision = ++_revision;
    final storage = store;
    if (storage == null || !storage.canWrite || summary == null) return;
    bool isCurrent() => _active && revision == _revision;
    _writes = _writes.then((_) async {
      if (!isCurrent()) return;
      try {
        await storage.save(summary, isCurrent: isCurrent);
        if (!isCurrent()) return;
        _lastUpdatedAt = DateTime.now();
        notifyListeners();
      } catch (_) {
        if (!isCurrent()) return;
        _hasSaveError = true;
        notifyListeners();
      }
    });
  }

  void retrySave() {
    final summary = _desired;
    _desired = null;
    _queueSave(summary);
    notifyListeners();
  }

  void _stopInputs() {
    ++_attempt;
    ++_revision;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    _subscriptions.clear();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopInputs();
    unawaited(_ownerSubscription?.cancel());
    super.dispose();
  }
}
