import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/nepal_district_directory.dart';
import '../../data/verified_district_coordinates.dart';
import '../../models/district_model.dart';
import '../../models/journey_record_model.dart';
import '../../models/place_model.dart';
import '../../models/recommendation_filters.dart';
import '../../models/route_estimate.dart';
import '../../models/travel_habits_model.dart';
import '../../services/route_estimate_service.dart';
import '../../services/travel_habits_service.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/entry_requirements.dart';
import '../../widgets/less_explored_label.dart';
import '../profile/profile_screen.dart' show showTripPlannerForm;

/// Trip-specific selections remain local to this route and never save to profile.
class YatraPlannerScreen extends StatefulWidget {
  const YatraPlannerScreen({
    super.key,
    required this.watchRanked,
    this.onOpenDistrict,
    this.onBack,
    this.saveTrip,
    this.habitsService,
    this.routeService = const RouteEstimateService(),
  });

  final WatchRankedRecommendations? watchRanked;
  final ValueChanged<DistrictModel>? onOpenDistrict;
  final VoidCallback? onBack;
  final Future<void> Function(JourneyRecordModel)? saveTrip;
  final TravelHabitsService? habitsService;
  final RouteEstimateService routeService;

  @override
  State<YatraPlannerScreen> createState() => _YatraPlannerScreenState();
}

class _YatraPlannerScreenState extends State<YatraPlannerScreen> {
  String? _origin;
  String? _experience;
  RecommendationSeason? _season;
  RecommendationDistance? _distance;
  TransportMode _transportMode = TransportMode.car;
  final _minimumBudgetController = TextEditingController();
  final _maximumBudgetController = TextEditingController();
  String? _budgetRangeError;
  bool _search = false;
  Stream<List<RankedRecommendation>>? _tripResults;
  Map<String, GeoCoordinate> _routeCenters = const {};
  final Map<String, List<RouteStopCandidate>> _routeWaypoints = {};

  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.routeService.loadBoundaries != null) {
      _loadRouteCenters();
    } else {
      _routeCenters = verifiedDistrictCoordinates;
    }
    final habits = widget.habitsService;
    if (habits != null) _loadSavedPreferences(habits);
  }

  @override
  void dispose() {
    _minimumBudgetController.dispose();
    _maximumBudgetController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedPreferences(TravelHabitsService service) async {
    try {
      final saved = await service.load();
      if (!mounted || saved == null) return;
      final origin = saved.startingDistrictId;
      setState(() {
        if (origin != null && NepalDistrictDirectory.byId(origin) != null) {
          _origin = origin;
        }
        _distance = _distanceFrom(saved.distance);
        _season = _seasonFrom(saved.season);
        _minimumBudgetController.text =
            saved.budgetMinimumNpr?.toString() ?? '';
        _maximumBudgetController.text =
            saved.budgetMaximumNpr?.toString() ?? '';
      });
    } catch (_) {
      // The planner still works locally if saved preferences cannot load.
    }
  }

  int? _parseBudget(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed);
  }

  bool _validateBudgetRange() {
    final minimumText = _minimumBudgetController.text.trim();
    final maximumText = _maximumBudgetController.text.trim();
    final minimum = _parseBudget(minimumText);
    final maximum = _parseBudget(maximumText);
    String? error;
    if (minimumText.isNotEmpty && (minimum == null || minimum < 0)) {
      error = 'Enter a nonnegative whole amount for the minimum budget.';
    } else if (maximumText.isNotEmpty && (maximum == null || maximum < 0)) {
      error = 'Enter a nonnegative whole amount for the maximum budget.';
    } else if (minimum != null && maximum != null && minimum > maximum) {
      error = 'Maximum budget must be at least the minimum.';
    }
    setState(() => _budgetRangeError = error);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
      return false;
    }
    return true;
  }

  static RecommendationDistance? _distanceFrom(String? value) =>
      switch (value) {
        'Nearby' => RecommendationDistance.near,
        'Medium distance' => RecommendationDistance.medium,
        'Long distance' => RecommendationDistance.far,
        _ => null,
      };

  static String? _distanceValue(RecommendationDistance? value) =>
      switch (value) {
        RecommendationDistance.near => 'Nearby',
        RecommendationDistance.medium => 'Medium distance',
        RecommendationDistance.far => 'Long distance',
        null => null,
      };

  static String _distanceLabel(RecommendationDistance value) => switch (value) {
    RecommendationDistance.near => 'Nearby',
    RecommendationDistance.medium => 'Medium distance',
    RecommendationDistance.far => 'Long distance',
  };

  static RecommendationSeason? _seasonFrom(String? value) => switch (value) {
    'Spring' => RecommendationSeason.spring,
    'Summer' => RecommendationSeason.summer,
    'Autumn' => RecommendationSeason.autumn,
    'Winter' => RecommendationSeason.winter,
    _ => null,
  };

  static String? _seasonValue(RecommendationSeason? value) => switch (value) {
    RecommendationSeason.spring => 'Spring',
    RecommendationSeason.summer => 'Summer',
    RecommendationSeason.autumn => 'Autumn',
    RecommendationSeason.winter => 'Winter',
    null => null,
  };

  TravelHabitsModel _mergePlannerPreferences(TravelHabitsModel base) =>
      base.replacePlannerPreferences(
        startingDistrictId: _origin,
        distance: _distanceValue(_distance),
        season: _seasonValue(_season),
        budgetMinimumNpr: _parseBudget(_minimumBudgetController.text),
        budgetMaximumNpr: _parseBudget(_maximumBudgetController.text),
      );

  Future<void> _savePlannerPreferences() async {
    final service = widget.habitsService;
    if (service == null) return;
    if (service is FirestoreTravelHabitsService) {
      await service.savePlannerPreferences(
        _mergePlannerPreferences(
          const TravelHabitsModel(
            travelFrequency: '',
            travelStyle: '',
            usualCompanions: '',
          ),
        ),
      );
      return;
    }
    final existing = await service.load();
    final base =
        existing ??
        const TravelHabitsModel(
          travelFrequency: '',
          travelStyle: '',
          usualCompanions: '',
        );
    await service.save(_mergePlannerPreferences(base));
  }

  Future<void> _loadRouteCenters() async {
    try {
      final centers = await widget.routeService
          .loadVerifiedDistrictCoordinates();
      if (mounted) setState(() => _routeCenters = centers);
    } catch (_) {
      // Keep verified coordinates unavailable rather than fabricating a route.
      if (mounted) setState(() => _routeCenters = const {});
    }
  }

  RouteStopCandidate _stopCandidate(String id, GeoCoordinate coordinate) {
    final district = NepalDistrictDirectory.byId(id);
    return RouteStopCandidate(
      id: id,
      name: district?.name ?? id,
      location: district == null
          ? id
          : '${district.name}, ${district.province}',
      coordinate: coordinate,
    );
  }

  RouteEstimate? _routeFor(DistrictModel destination) {
    final originId = _origin;
    if (originId == null) return null;
    final origin = _routeCenters[originId];
    final target = _routeCenters[destination.id];
    if (origin == null || target == null) return null;
    final waypoints =
        _routeWaypoints[destination.id] ?? const <RouteStopCandidate>[];
    return RouteEstimateService.estimate(
      origin: origin,
      destination: target,
      mode: _transportMode,
      waypoints: waypoints,
      stops: [
        for (final entry in _routeCenters.entries)
          if (entry.key != originId && entry.key != destination.id)
            _stopCandidate(entry.key, entry.value),
      ],
    );
  }

  void _addRouteStop(String destinationId, RouteStopCandidate stop) {
    final stops = _routeWaypoints.putIfAbsent(destinationId, () => []);
    if (stops.any((existing) => existing.id == stop.id)) return;
    setState(() => stops.add(stop));
  }

  void _removeRouteStop(String destinationId, String stopId) {
    final stops = _routeWaypoints[destinationId];
    if (stops == null || !stops.any((stop) => stop.id == stopId)) return;
    setState(() => stops.removeWhere((stop) => stop.id == stopId));
  }

  Future<void> _showStopPicker(String destinationId) async {
    final originId = _origin;
    final selectedIds = {
      for (final stop
          in _routeWaypoints[destinationId] ?? const <RouteStopCandidate>[])
        stop.id,
    };
    final options = [
      for (final entry in _routeCenters.entries)
        if (entry.key != originId &&
            entry.key != destinationId &&
            !selectedIds.contains(entry.key))
          _stopCandidate(entry.key, entry.value),
    ]..sort((a, b) => a.name.compareTo(b.name));
    if (options.isEmpty) return;
    final selected = await showModalBottomSheet<RouteStopCandidate>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Add a stop along the route',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: options.length,
                itemBuilder: (context, index) {
                  final option = options[index];
                  return ListTile(
                    key: ValueKey('stop-option-$destinationId-${option.id}'),
                    leading: const Icon(Icons.place_outlined),
                    title: Text(option.name),
                    subtitle: Text(option.location),
                    onTap: () => Navigator.pop(sheetContext, option),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) _addRouteStop(destinationId, selected);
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

  Future<void> _findYatra() async {
    if (!_validateBudgetRange()) return;
    if (_distance != null && _origin == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose a starting district to filter by distance.'),
        ),
      );
      return;
    }
    try {
      _tripResults = widget.watchRanked?.call();
    } catch (error, stack) {
      _tripResults = Stream.error(error, stack);
    }
    setState(() => _search = true);
    try {
      await _savePlannerPreferences();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Planner preferences could not be saved. Your current plan still applies here.',
            ),
          ),
        );
      }
    }
  }

  bool _matchesTrip(RankedRecommendation item) {
    // The selected origin is used to avoid recommending the same district as
    // the destination and selects which distance metadata applies.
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
    final budget = RecommendationBudget(
      minimumNpr: _parseBudget(_minimumBudgetController.text),
      maximumNpr: _parseBudget(_maximumBudgetController.text),
    );
    if (budget.isActive && !budget.overlaps(item.estimatedBudget)) {
      return false;
    }
    if (_distance != null &&
        (_origin == null || item.distanceByOrigin[_origin] != _distance)) {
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
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Plan your next journey',
              style: ShowcaseTheme.heading(size: 26)
                  .copyWith(color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey('origin-${_origin ?? ''}'),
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
              onChanged: (value) => setState(() {
                _origin = value;
                _routeWaypoints.clear();
              }),
            ),
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'The starting district is excluded from destinations. Distance ranking is unavailable; road distance and travel time are estimated from verified district coordinates.',
              ),
            ),
            const SizedBox(height: 12),
            Card(
              key: const ValueKey('budget-range-section'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Budget range (NPR)',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: _minimumBudgetController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Minimum budget',
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: _maximumBudgetController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            decoration: const InputDecoration(
                              labelText: 'Maximum budget',
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (_budgetRangeError != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          _budgetRangeError!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TransportMode>(
              key: const ValueKey('transport-mode'),
              initialValue: _transportMode,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Transport mode'),
              items: TransportMode.values
                  .map(
                    (mode) =>
                        DropdownMenuItem(value: mode, child: Text(mode.label)),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null || value == _transportMode) return;
                setState(() => _transportMode = value);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<RecommendationDistance>(
              key: const ValueKey('distance-section'),
              initialValue: _distance,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Distance preference',
              ),
              items: RecommendationDistance.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(_distanceLabel(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _distance = value),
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
              key: ValueKey('season-${_season?.name ?? ''}'),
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
                  'Budget and duration filters are unavailable for districts without verified cost or trip-duration data.',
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
                                    tooltip:
                                        'Plan trip to ${item.district.name}',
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
                                if (_routeFor(item.district)
                                    case final route?) ...[
                                  _routeSummary(item.district.id, route),
                                  _routeStops(item.district.id, route),
                                ] else
                                  _routeUnavailable(item.district.id),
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
    ),
  );

  Widget _routeStops(String destinationId, RouteEstimate route) {
    final selectedIds = {
      for (final stop
          in _routeWaypoints[destinationId] ?? const <RouteStopCandidate>[])
        stop.id,
    };
    final hasAvailableCandidate = _routeCenters.keys.any(
      (id) => id != _origin && id != destinationId && !selectedIds.contains(id),
    );
    return Padding(
      key: ValueKey('route-stops-$destinationId'),
      padding: const EdgeInsets.only(top: 6, bottom: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Verified stops along the route',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              TextButton.icon(
                key: ValueKey('add-stop-$destinationId'),
                onPressed: hasAvailableCandidate
                    ? () => _showStopPicker(destinationId)
                    : null,
                icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                label: const Text('Add stop'),
              ),
            ],
          ),
          if (route.stops.isEmpty)
            Text(
              hasAvailableCandidate
                  ? 'No verified stops are near this route yet.'
                  : 'No verified stops are available for this route.',
            )
          else
            for (final stop in route.stops)
              Padding(
                key: ValueKey('route-stop-$destinationId-${stop.id}'),
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Icon(Icons.place_outlined, size: 18),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        '${stop.name} — ${stop.location} • ${stop.distanceLabel}',
                      ),
                    ),
                    if (selectedIds.contains(stop.id))
                      IconButton(
                        key: ValueKey('remove-stop-$destinationId-${stop.id}'),
                        tooltip: 'Remove stop ${stop.name}',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.remove_circle_outline, size: 20),
                        onPressed: () =>
                            _removeRouteStop(destinationId, stop.id),
                      )
                    else
                      IconButton(
                        key: ValueKey('add-stop-$destinationId-${stop.id}'),
                        tooltip: 'Add stop ${stop.name}',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.add_circle_outline, size: 20),
                        onPressed: () => _addRouteStop(
                          destinationId,
                          RouteStopCandidate(
                            id: stop.id,
                            name: stop.name,
                            location: stop.location,
                            coordinate: stop.coordinate,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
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
          'Route estimate (${route.mode.label}): ${route.distanceLabel} • ${route.durationLabel}',
        ),
      ),
    ],
  ),
);

Widget _routeUnavailable(String destinationId) => Padding(
  key: ValueKey('route-unavailable-$destinationId'),
  padding: const EdgeInsets.only(top: 6, bottom: 2),
  child: const Row(
    children: [
      Icon(Icons.route_outlined, size: 18),
      SizedBox(width: 6),
      Expanded(
        child: Text('Route estimate unavailable: coordinates not available.'),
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
