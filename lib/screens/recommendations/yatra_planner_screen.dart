import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../data/verified_district_coordinates.dart';
import '../../models/district_model.dart';
import '../../models/journey_record_model.dart';
import '../../models/place_model.dart';
import '../../models/route_estimate.dart';
import '../profile/profile_screen.dart' show showTripPlannerForm;
import '../../models/recommendation_filters.dart';
import '../../services/route_estimate_service.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/entry_requirements.dart';
import '../../widgets/less_explored_label.dart';

/// Trip-specific selections remain local to this route and never save to profile.
class YatraPlannerScreen extends StatefulWidget {
  const YatraPlannerScreen({
    super.key,
    required this.watchRanked,
    this.onOpenDistrict,
    this.onBack,
    this.saveTrip,
    this.routeService = const RouteEstimateService(),
  });

  final WatchRankedRecommendations? watchRanked;
  final ValueChanged<DistrictModel>? onOpenDistrict;
  final VoidCallback? onBack;
  final Future<void> Function(JourneyRecordModel)? saveTrip;
  final RouteEstimateService routeService;

  @override
  State<YatraPlannerScreen> createState() => _YatraPlannerScreenState();
}

class _YatraPlannerScreenState extends State<YatraPlannerScreen> {
  String? _origin;
  String? _experience;
  RecommendationSeason? _season;
  bool _search = false;
  Stream<List<RankedRecommendation>>? _tripResults;
  Map<String, GeoCoordinate> _routeCenters = verifiedDistrictCoordinates;

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.routeService.loadBoundaries != null) _loadRouteCenters();
  }

  Future<void> _loadRouteCenters() async {
    try {
      final centers = await widget.routeService
          .loadVerifiedDistrictCoordinates();
      if (mounted) setState(() => _routeCenters = centers);
    } catch (_) {
      // Routes stay unavailable if verified coordinates cannot be loaded.
    }
  }

  RouteEstimate? _routeFor(DistrictModel destination) {
    final originId = _origin;
    if (originId == null) return null;
    final origin = _routeCenters[originId];
    final target = _routeCenters[destination.id];
    if (origin == null || target == null) return null;
    return RouteEstimateService.estimate(origin: origin, destination: target);
  }

  Future<void> _plan(DistrictModel district) async {
    if (_saving) return;
    final save = widget.saveTrip;
    if (save == null) return;
    final record = await showTripPlannerForm(context, district.name);
    if (!mounted || record == null) return;
    setState(() => _saving = true);
    try {
      await save(record);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Trip saved to your profile.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save the trip. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _findYatra() {
    try {
      _tripResults = widget.watchRanked?.call();
    } catch (error, stack) {
      _tripResults = Stream.error(error, stack);
    }
    setState(() => _search = true);
  }

  bool _matchesTrip(RankedRecommendation item) {
    // The selected origin is used to avoid recommending the same district as
    // the destination. It does not imply a route or distance calculation.
    if (_origin != null && item.district.id == _origin) return false;
    if (_experience != null &&
        !item.district.experienceTypes.any(
          (value) => value.toLowerCase() == _experience!.toLowerCase(),
        )) {
      return false;
    }
    if (_season != null &&
        !item.seasons.contains(_season) &&
        !_catalogSeasonMatches(item.district, _season!)) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).scaffoldBackgroundColor,
    appBar: AppBar(
      leading: widget.onBack == null
          ? null
          : BackButton(onPressed: widget.onBack),
      title: const Text('Plan Your Yatra'),
    ),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Plan your next journey',
            style: ShowcaseTheme.heading(size: 26)
                .copyWith(color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _origin,
            isExpanded: true,
            menuMaxHeight: 320,
            decoration: const InputDecoration(labelText: 'Starting district'),
            items: [
              for (final district in NepalDistrictDirectory.districts)
                DropdownMenuItem(
                  value: district.id,
                  child: Text(district.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (value) => setState(() => _origin = value),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(
              'The starting district is excluded from destinations. Distance ranking is unavailable; road distance and travel time are estimated from verified district coordinates.',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _experience,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Experience preference',
            ),
            items:
                const [
                      'Nature',
                      'Adventure',
                      'Culture',
                      'Historical',
                      'Food',
                      'Religious/Spiritual',
                    ]
                    .map(
                      (value) =>
                          DropdownMenuItem(value: value, child: Text(value)),
                    )
                    .toList(),
            onChanged: (value) => setState(() => _experience = value),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<RecommendationSeason>(
            initialValue: _season,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Preferred season'),
            items: RecommendationSeason.values
                .map(
                  (value) =>
                      DropdownMenuItem(value: value, child: Text(value.name)),
                )
                .toList(),
            onChanged: (value) => setState(() => _season = value),
          ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Budget and duration filters are unavailable until verified district costs and trip-duration data are provided.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: widget.watchRanked == null ? null : _findYatra,
            child: const Text('Find My Yatra'),
          ),
          if (_search) ...[
            const SizedBox(height: 18),
            StreamBuilder<List<RankedRecommendation>>(
              stream: _tripResults,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      const Text('Trips could not be loaded.'),
                      TextButton(
                        onPressed: _findYatra,
                        child: const Text('Retry'),
                      ),
                    ],
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final results = snapshot.data!.where(_matchesTrip).toList();
                if (results.isEmpty) {
                  return const Text(
                    'No destinations match these trip preferences yet.',
                  );
                }
                return Column(
                  children: [
                    for (final item in results)
                      Card(
                        child: ListTile(
                          title: Text(item.district.name),
                          trailing: widget.saveTrip == null
                              ? null
                              : IconButton(
                                  tooltip: 'Plan trip to ${item.district.name}',
                                  icon: Icon(
                                    Icons.add_circle_outline,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                  ),
                                  onPressed: _saving
                                      ? null
                                      : () => _plan(item.district),
                                ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (item.district.lessExplored == true)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: LessExploredLabel(
                                    key: ValueKey(
                                      'yatra-less-explored-${item.district.id}',
                                    ),
                                  ),
                                ),
                              Text(item.reasons.join(' ')),
                              if (_routeFor(item.district) case final route?)
                                _routeSummary(item.district.id, route),
                              _tickets(item.district),
                            ],
                          ),
                          onTap: widget.onOpenDistrict == null
                              ? null
                              : () => widget.onOpenDistrict!(item.district),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    ),
  );
}

Widget _routeSummary(String destinationId, RouteEstimate route) => Padding(
  key: ValueKey('route-estimate-$destinationId'),
  padding: const EdgeInsets.only(top: 6, bottom: 2),
  child: Row(
    children: [
      const Icon(Icons.route_outlined, size: 18),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          'Route estimate: ${route.distanceLabel} • ${route.durationLabel}',
        ),
      ),
    ],
  ),
);

Widget _tickets(DistrictModel district) {
  final ref = district.catalogRef;
  if (ref == null || ref.path != 'districts/${district.id}') {
    return const EntryRequirements(parent: null);
  }
  return EntryRequirements(
    parent: ref,
    districtName: district.name,
    loadPlaces: () async {
      // A single server read avoids treating an empty offline cache as a
      // district with no places. Only the chosen place loads its requirements.
      final result = await ref.firestore
          .collection('places')
          .where('districtId', isEqualTo: district.id)
          .get(const GetOptions(source: Source.server));
      final places =
          result.docs
              .map(PlaceModel.fromFirestore)
              .where(
                (p) =>
                    p.districtId == district.id &&
                    p.catalogRef?.path == 'places/${p.id}' &&
                    p.name.trim().isNotEmpty,
              )
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));
      return [
        for (final place in places)
          (
            name: place.name,
            load: () => EntryRequirements.fetch(place.catalogRef),
          ),
      ];
    },
  );
}

bool _catalogSeasonMatches(
  DistrictModel district,
  RecommendationSeason season,
) {
  final catalogValue = district.travelDetails['bestSeason']?.toLowerCase();
  if (catalogValue == null ||
      catalogValue.trim().isEmpty ||
      catalogValue == DistrictModel.unavailableInformation.toLowerCase()) {
    return false;
  }
  final aliases = switch (season) {
    RecommendationSeason.spring => const ['spring', 'march', 'april', 'may'],
    RecommendationSeason.summer => const ['summer', 'june', 'july', 'august'],
    RecommendationSeason.autumn => const [
      'autumn',
      'fall',
      'september',
      'october',
      'november',
    ],
    RecommendationSeason.winter => const [
      'winter',
      'december',
      'january',
      'february',
    ],
  };
  return aliases.any(catalogValue.contains);
}
