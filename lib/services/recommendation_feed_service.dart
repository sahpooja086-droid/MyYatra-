import 'dart:async';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../data/nepal_district_boundaries.dart';
import '../data/nepal_district_directory.dart';
import '../models/district_model.dart';
import '../models/recommendation_filters.dart';
import '../models/travel_habits_model.dart';
import 'travel_habits_service.dart';

/// Loads the owner-scoped preferences used as the initial recommendation
/// filters. Returns null when the traveller has not saved any preferences.
Future<RecommendationFilters?> loadRecommendationFilters(
  TravelHabitsService service,
) async {
  final habits = await service.load();
  if (habits == null || !habits.hasSavedPreferences) return null;
  return habits.toRecommendationFilters();
}

/// Turns catalog districts into ranked recommendation entries carrying the
/// metadata required by budget, distance, and season filters.
///
/// Metadata that cannot be determined from the catalog is deliberately left
/// absent so active filters reject the entry instead of inventing a match.
class RecommendationFeedService {
  RecommendationFeedService({
    required FirebaseAuth auth,
    required FirebaseFirestore firestore,
    Stream<List<DistrictModel>> Function()? watchDistricts,
    Future<List<DistrictBoundary>> Function()? loadBoundaries,
  }) : _watchDistricts = watchDistricts,
       _loadBoundaries = loadBoundaries ?? NepalDistrictBoundaries.load {
    _firestore = firestore;
    _districts = watchDistricts == null
        ? firestore.collection('districts').snapshots().map(
            (snapshot) => snapshot.docs
                .map(DistrictModel.fromFirestore)
                .toList(growable: false),
          )
        : null;
  }

  final Stream<List<DistrictModel>> Function()? _watchDistricts;
  final Future<List<DistrictBoundary>> Function() _loadBoundaries;
  late final FirebaseFirestore _firestore;
  Stream<List<DistrictModel>>? _districts;

  Stream<List<RankedRecommendation>> watchRanked() async* {
    final catalog = _watchDistricts?.call() ?? _districts!;
    List<DistrictBoundary>? boundaries;
    try {
      boundaries = await _loadBoundaries();
    } catch (_) {
      boundaries = null;
    }
    final centers = {
      for (final boundary in boundaries ?? const <DistrictBoundary>[])
        boundary.id: boundary.center,
    };
    await for (final districts in catalog) {
      final byId = <String, DistrictModel>{
        for (final district in districts)
          if (NepalDistrictDirectory.byId(district.id) != null)
            district.id: district,
      };
      final ordered = [...districts]
        ..sort((a, b) {
          final byName = a.name.compareTo(b.name);
          return byName == 0 ? a.id.compareTo(b.id) : byName;
        });
      yield [
        for (final district in ordered)
          if (byId.containsKey(district.id))
            _rankedRecommendation(
              district: district,
              centers: centers,
              districtIds: byId.keys,
            ),
      ];
    }
  }

  RankedRecommendation _rankedRecommendation({
    required DistrictModel district,
    required Map<String, dynamic> centers,
    required Iterable<String> districtIds,
  }) {
    final originCenter = centers[district.id];
    final distanceByOrigin = <String, RecommendationDistance>{};
    if (originCenter != null) {
      for (final originId in districtIds) {
        final center = centers[originId];
        if (center == null) continue;
        final kilometers = _distanceKm(
          originCenter.latitude,
          originCenter.longitude,
          center.latitude,
          center.longitude,
        );
        distanceByOrigin[originId] = kilometers <= 100
            ? RecommendationDistance.near
            : kilometers <= 250
            ? RecommendationDistance.medium
            : RecommendationDistance.far;
      }
    }
    return RankedRecommendation(
      district: district,
      estimatedBudget: parseEstimatedBudget(
        district.travelDetails['estimatedCost'],
      ),
      distanceByOrigin: distanceByOrigin,
      seasons: parseSeasons(district.travelDetails['bestSeason']),
    );
  }
}

/// Parses a clear numeric range such as `1,000 to 2,000` or `NPR 1500-3000`.
/// Prose without numeric bounds returns null.
RecommendationBudget? parseEstimatedBudget(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final matches = RegExp(r'\d[\d,]*').allMatches(raw).toList();
  if (matches.isEmpty) return null;
  int? value(RegExpMatch match) =>
      int.tryParse(match.group(0)!.replaceAll(',', ''));
  if (matches.length == 1) {
    final single = value(matches.single);
    return single == null || single < 0
        ? null
        : RecommendationBudget(minimumNpr: single, maximumNpr: single);
  }
  final first = value(matches.first);
  final second = value(matches[1]);
  if (first == null || second == null || first < 0 || second < 0) return null;
  final minimum = math.min(first, second);
  final maximum = math.max(first, second);
  return RecommendationBudget(minimumNpr: minimum, maximumNpr: maximum);
}

/// Recognises explicit season words in the catalog's best-season text.
Set<RecommendationSeason> parseSeasons(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const {};
  final lower = raw.toLowerCase();
  final seasons = <RecommendationSeason>{};
  if (lower.contains('spring') ||
      RegExp(r'\b(mar|march|apr|april|may)\b').hasMatch(lower)) {
    seasons.add(RecommendationSeason.spring);
  }
  if (lower.contains('summer') ||
      RegExp(r'\b(jun|june|jul|july|aug|august)\b').hasMatch(lower)) {
    seasons.add(RecommendationSeason.summer);
  }
  if (lower.contains('autumn') ||
      lower.contains('fall') ||
      RegExp(r'\b(sep|sept|september|oct|october|nov|november)\b')
          .hasMatch(lower)) {
    seasons.add(RecommendationSeason.autumn);
  }
  if (lower.contains('winter') ||
      RegExp(r'\b(dec|december|jan|january|feb|february)\b').hasMatch(lower)) {
    seasons.add(RecommendationSeason.winter);
  }
  return seasons;
}

double _distanceKm(
  double fromLatitude,
  double fromLongitude,
  double toLatitude,
  double toLongitude,
) {
  double radians(double degrees) => degrees * math.pi / 180;
  final latitudeDelta = radians(toLatitude - fromLatitude);
  final longitudeDelta = radians(toLongitude - fromLongitude);
  final fromLat = radians(fromLatitude);
  final toLat = radians(toLatitude);
  final a =
      math.sin(latitudeDelta / 2) * math.sin(latitudeDelta / 2) +
      math.cos(fromLat) *
          math.cos(toLat) *
          math.sin(longitudeDelta / 2) *
          math.sin(longitudeDelta / 2);
  return 6371.0088 * 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
}
