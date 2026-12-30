import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../models/recommendation_filters.dart';
import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/less_explored_label.dart';
import '../../widgets/showcase_widgets.dart';
import '../districts/district_detail_screen.dart' show DistrictCultureDetails;
import '../culture/explore_culture_screen.dart' show LoadDistrictCulture;

class RecommendationsScreen extends StatefulWidget {
  const RecommendationsScreen({
    super.key,
    this.watchRanked,
    this.watchSetupComplete,
    this.onFinishSetup,
    this.loadPreferences,
    this.watchPreferences,
    this.onOpenDistrict,
    this.loadCulturalInfo,
  });

  final WatchRankedRecommendations? watchRanked;
  final Stream<bool> Function()? watchSetupComplete;
  final VoidCallback? onFinishSetup;
  final LoadRecommendationPreferences? loadPreferences;
  final Stream<RecommendationFilters> Function()? watchPreferences;
  final ValueChanged<DistrictModel>? onOpenDistrict;
  final LoadDistrictCulture? loadCulturalInfo;

  @override
  State<RecommendationsScreen> createState() => _RecommendationsScreenState();
}

class _RecommendationsScreenState extends State<RecommendationsScreen> {
  static const _empty = RecommendationFilters();
  RecommendationFilters _saved = _empty;
  RecommendationFilters _filters = _empty;
  late Future<void> _preferences;
  late Stream<List<RankedRecommendation>>? _recommendations;
  late Stream<bool>? _setup;
  bool _preferenceError = false;
  bool _manuallySelected = false;
  StreamSubscription<RecommendationFilters>? _preferenceSubscription;

  @override
  void initState() {
    super.initState();
    _preferences = _loadPreferences();
    _recommendations = _watch();
    _setup = _watchSetup();
  }

  Stream<List<RankedRecommendation>>? _watch() {
    try {
      return widget.watchRanked?.call();
    } catch (error, stack) {
      return Stream.error(error, stack);
    }
  }

  Stream<bool>? _watchSetup() {
    final watch = widget.watchSetupComplete;
    if (watch == null) return null;
    try {
      return watch();
    } catch (error, stack) {
      return Stream.error(error, stack);
    }
  }

  Future<void> _loadPreferences() async {
    _preferenceError = false;
    final watchPreferences = widget.watchPreferences;
    if (watchPreferences != null) {
      await _preferenceSubscription?.cancel();
      if (!mounted) return;
      final first = Completer<void>();
      void loaded() {
        if (!first.isCompleted) first.complete();
      }

      try {
        _preferenceSubscription = watchPreferences().listen(
          (saved) {
            if (!mounted) return;
            setState(() => _acceptSaved(saved));
            loaded();
          },
          onError: (Object _) {
            if (!mounted) return;
            setState(() => _preferenceError = true);
            loaded();
          },
          onDone: loaded,
        );
      } catch (_) {
        _preferenceError = true;
        loaded();
      }
      return first.future;
    }
    try {
      final saved = await widget.loadPreferences?.call() ?? _empty;
      if (!mounted) return;
      _acceptSaved(saved);
    } catch (_) {
      if (mounted) _preferenceError = true;
    }
  }

  void _acceptSaved(RecommendationFilters saved) {
    final origin = saved.originDistrictId;
    final validOrigin =
        origin != null && NepalDistrictDirectory.byId(origin) != null;
    _preferenceError = false;
    _saved = RecommendationFilters(
      budget: saved.budget.isValid ? saved.budget : _empty.budget,
      distance: validOrigin ? saved.distance : null,
      originDistrictId: validOrigin ? origin : null,
      season: saved.season,
      preferredExperiences: {
        for (final value in saved.experiences)
          if (ShowcaseCategory.fromCatalogKey(value) case final category?)
            category.catalogKey,
      },
      lessExploredOnly: saved.lessExploredOnly,
    );
    if (!_manuallySelected) _filters = _saved;
  }

  @override
  void dispose() {
    unawaited(_preferenceSubscription?.cancel());
    super.dispose();
  }

  Future<void> _openFilters() async {
    final filters = await showModalBottomSheet<RecommendationFilters>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: _filters, saved: _saved),
    );
    if (mounted && filters != null) {
      setState(() {
        _manuallySelected = true;
        _filters = filters;
      });
    }
  }

  @override
  Widget build(BuildContext context) => ShowcaseTheme(
    child: FutureBuilder<void>(
      future: _preferences,
      builder: (context, preferences) {
        final ready = preferences.connectionState == ConnectionState.done;
        return Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          appBar: AppBar(
            title: const Text('Recommendations'),
            titleTextStyle: _heading(context, 22),
            backgroundColor: Theme.of(context).scaffoldBackgroundColor,
            foregroundColor: Theme.of(context).colorScheme.primary,
            actions: [
              IconButton(
                tooltip: 'Filter recommendations',
                onPressed: ready ? _openFilters : null,
                icon: const Icon(Icons.filter_alt_outlined),
              ),
            ],
          ),
          body: ShowcasePaper(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Theme.of(context).scaffoldBackgroundColor,
                Theme.of(context).colorScheme.surface,
              ],
            ),
            child: SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: Column(
                    children: [
                      if (ready) _categories(),
                      if (ready && _preferenceError)
                        Padding(
                          padding: const EdgeInsets.all(AppSpace.compact),
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              const Text(
                                'Saved preferences could not be loaded.',
                              ),
                              TextButton(
                                onPressed: () => setState(
                                  () => _preferences = _loadPreferences(),
                                ),
                                child: const Text('Retry preferences'),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: ready
                            ? _setupGate()
                            : const Center(child: CircularProgressIndicator()),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _categories() => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppSpace.gutter),
    child: Row(
      children: [
        for (final category in <ShowcaseCategory?>[
          null,
          ...ShowcaseCategory.values,
        ])
          Padding(
            padding: const EdgeInsets.only(right: AppSpace.compact),
            child: ShowcaseFilterChip(
              label: category?.label ?? 'All',
              selected: category == null
                  ? _filters.experiences.isEmpty
                  : _filters.experiences.contains(category.catalogKey),
              category: category,
              onSelected: (selected) => setState(() {
                _manuallySelected = true;
                _filters = _filters.withExperience(
                  selected ? category?.catalogKey : null,
                );
              }),
              selectedColor: Theme.of(context).colorScheme.primary,
            ),
          ),
      ],
    ),
  );

  Widget _setupGate() {
    final setup = _setup;
    if (setup == null) return _results();
    return StreamBuilder<bool>(
      stream: setup,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _list(
            notice: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Your setup status could not be checked.'),
                TextButton(
                  onPressed: () => setState(() => _setup = _watchSetup()),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.data == true) return _results();
        return _list(
          notice: _SetupRequired(onFinishSetup: widget.onFinishSetup),
        );
      },
    );
  }

  Widget _results() {
    if (_recommendations == null) {
      return _list(
        notice: const Text(
          'Personalized recommendations are not available yet.',
        ),
      );
    }
    return StreamBuilder<List<RankedRecommendation>>(
      stream: _recommendations,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _list(
            notice: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Recommendations could not be loaded.'),
                TextButton(
                  onPressed: () => setState(() => _recommendations = _watch()),
                  child: const Text('Retry'),
                ),
              ],
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final ranked = snapshot.data ?? const [];
        final matches = ranked.where(_filters.matches).toList(growable: false);
        if (matches.isEmpty) {
          return _list(notice: Text(_emptyMessage(ranked)));
        }
        return _list(items: matches);
      },
    );
  }

  String _emptyMessage(List<RankedRecommendation> ranked) {
    if (ranked.isEmpty) return 'There are no recommendations to show yet.';
    final unavailable = <String>[];
    if (_filters.budget.isActive &&
        ranked.any((item) => item.estimatedBudget == null)) {
      unavailable.add('verified cost ranges');
    }
    if (_filters.distance != null &&
        ranked.any(
          (item) => item.distanceByOrigin[_filters.originDistrictId] == null,
        )) {
      unavailable.add('verified distances for the selected origin');
    }
    if (_filters.season != null && ranked.any((item) => item.seasons.isEmpty)) {
      unavailable.add('catalog season information');
    }
    if (unavailable.isNotEmpty) {
      return 'No recommendations match your filters using the available data. Some destinations could not be checked because ${unavailable.join(', ')} are missing. Clear or change a filter to see more destinations.';
    }
    return 'No recommendations match your filters. Try a wider budget or clear a filter.';
  }

  Widget _list({Widget? notice, List<RankedRecommendation> items = const []}) =>
      CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            sliver: SliverList.builder(
              itemCount: notice != null ? 1 : items.length,
              itemBuilder: (context, index) {
                if (notice != null) return ShowcaseCard(child: notice);
                final item = items[index];
                final district = item.district;
                final detail = widget.onOpenDistrict;
                final labels = district.experienceTypes
                    .map((key) => ShowcaseCategory.fromCatalogKey(key)?.label)
                    .whereType<String>();
                return Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.compact),
                  child: ShowcaseCard(
                    key: ValueKey(district.id),
                    onTap: detail == null ? null : () => detail(district),
                    padding: const EdgeInsets.all(AppSpace.gap),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            ShowcaseThumbnail(imageUrl: item.imageUrl),
                            const SizedBox(width: AppSpace.gap),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    district.name,
                                    style: _heading(context, 19),
                                  ),
                                  Text(district.province),
                                  if (district.lessExplored == true)
                                    Padding(
                                      padding: const EdgeInsets.only(top: 4),
                                      child: LessExploredLabel(
                                        key: ValueKey(
                                          'less-explored-${district.id}',
                                        ),
                                      ),
                                    ),
                                  if (labels.isNotEmpty)
                                    Text(
                                      labels.join(' · '),
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                  for (final reason in item.reasons)
                                    Text(
                                      reason,
                                      style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            if (detail != null)
                              Icon(
                                Icons.chevron_right,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                          ],
                        ),
                        _RecommendationCulturePreview(
                          districtId: district.id,
                          loadCulturalInfo: widget.loadCulturalInfo,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SliverFillRemaining(
            hasScrollBody: false,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ShowcaseHimalayanArtwork(height: 94),
            ),
          ),
        ],
      );
}

class _RecommendationCulturePreview extends StatefulWidget {
  const _RecommendationCulturePreview({
    required this.districtId,
    required this.loadCulturalInfo,
  });

  final String districtId;
  final LoadDistrictCulture? loadCulturalInfo;

  @override
  State<_RecommendationCulturePreview> createState() =>
      _RecommendationCulturePreviewState();
}

class _RecommendationCulturePreviewState
    extends State<_RecommendationCulturePreview> {
  Future<DistrictCulturalInfo?>? _load;

  @override
  void didUpdateWidget(covariant _RecommendationCulturePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.districtId != widget.districtId ||
        oldWidget.loadCulturalInfo != widget.loadCulturalInfo) {
      _load = null;
    }
  }

  void _expand(bool expanded) {
    if (!expanded || _load != null) return;
    final fetch = widget.loadCulturalInfo;
    setState(() {
      _load = fetch == null
          ? Future<DistrictCulturalInfo?>.value(null)
          : Future.sync(() => fetch(widget.districtId));
    });
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    key: ValueKey('recommendation-culture-${widget.districtId}'),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(top: 4),
    title: const Text('Festival and food preview'),
    onExpansionChanged: _expand,
    children: [
      if (_load != null)
        FutureBuilder<DistrictCulturalInfo?>(
          future: _load,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const LinearProgressIndicator(
                key: Key('recommendation-culture-loading'),
              );
            }
            if (snapshot.hasError) {
              return const Align(
                alignment: Alignment.centerLeft,
                child: Text('Cultural information is temporarily unavailable.'),
              );
            }
            final info = snapshot.data;
            if (info == null || info.districtId != widget.districtId) {
              return const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Cultural information is not available for this district yet.',
                ),
              );
            }
            if (info.isEmpty) {
              return const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Cultural information is not available for this district yet.',
                ),
              );
            }
            return DistrictCultureDetails(
              festivals: info.festivals.take(3).toList(growable: false),
              localFoods: info.localDishes.take(3).toList(growable: false),
            );
          },
        ),
    ],
  );
}

TextStyle _heading(BuildContext context, double size) =>
    ShowcaseTheme.heading(size: size)
        .copyWith(color: Theme.of(context).colorScheme.primary);

class _SetupRequired extends StatelessWidget {
  const _SetupRequired({this.onFinishSetup});

  final VoidCallback? onFinishSetup;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(
        Icons.pin_drop_outlined,
        color: Theme.of(context).colorScheme.primary,
        size: 32,
      ),
      const SizedBox(height: AppSpace.compact),
      Text('Finish your setup first', style: _heading(context, 20)),
      const SizedBox(height: AppSpace.compact),
      const Text(
        'Complete the visited districts setup before opening personalized recommendations.',
      ),
      if (onFinishSetup != null) ...[
        const SizedBox(height: AppSpace.gap),
        ElevatedButton.icon(
          style: AppTheme.primaryButton,
          onPressed: onFinishSetup,
          icon: const Icon(Icons.pin_drop_outlined),
          label: const Text('Finish setup'),
        ),
      ],
    ],
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.saved});
  final RecommendationFilters initial;
  final RecommendationFilters saved;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  final _form = GlobalKey<FormState>();
  final _minimum = TextEditingController();
  final _maximum = TextEditingController();
  late RecommendationFilters _draft;

  @override
  void initState() {
    super.initState();
    _load(widget.initial);
  }

  void _load(RecommendationFilters filters) {
    _draft = filters;
    _minimum.text = filters.budget.minimumNpr?.toString() ?? '';
    _maximum.text = filters.budget.maximumNpr?.toString() ?? '';
  }

  @override
  void dispose() {
    _minimum.dispose();
    _maximum.dispose();
    super.dispose();
  }

  int? _amount(String value) => int.tryParse(value.trim());

  String? _validateAmount(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final amount = _amount(text);
    return amount == null || amount < 0
        ? 'Enter a nonnegative whole amount.'
        : null;
  }

  void _apply() {
    if (!_form.currentState!.validate()) return;
    Navigator.pop(
      context,
      RecommendationFilters(
        budget: RecommendationBudget(
          minimumNpr: _amount(_minimum.text),
          maximumNpr: _amount(_maximum.text),
        ),
        distance: _draft.distance,
        originDistrictId: _draft.originDistrictId,
        season: _draft.season,
        experience: _draft.experience,
        preferredExperiences: _draft.preferredExperiences,
        lessExploredOnly: _draft.lessExploredOnly,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ShowcaseTheme(
    child: Form(
      key: _form,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Filter recommendations', style: _heading(context, 24)),
                const SizedBox(height: AppSpace.gutter),
                Text('Budget (NPR)', style: _heading(context, 17)),
                const Text(
                  'Budget filtering uses only catalog cost ranges; destinations without a usable range cannot match.',
                ),
                const SizedBox(height: AppSpace.compact),
                TextFormField(
                  controller: _minimum,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Minimum budget',
                  ),
                  validator: _validateAmount,
                ),
                const SizedBox(height: AppSpace.compact),
                TextFormField(
                  controller: _maximum,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Maximum budget',
                  ),
                  validator: (value) {
                    final invalid = _validateAmount(value);
                    if (invalid != null) return invalid;
                    final min = _amount(_minimum.text);
                    final max = _amount(_maximum.text);
                    return min != null && max != null && max < min
                        ? 'Maximum must be at least the minimum.'
                        : null;
                  },
                ),
                const SizedBox(height: AppSpace.gutter),
                Text('Distance', style: _heading(context, 17)),
                const Text(
                  'Distance filtering requires verified distance data for the selected starting district.',
                ),
                _choices(
                  selected: _draft.distance,
                  options: RecommendationDistance.values,
                  anyLabel: 'Any distance',
                  onSelect: (distance) => setState(
                    () => _draft = RecommendationFilters(
                      distance: distance,
                      originDistrictId: _draft.originDistrictId,
                      season: _draft.season,
                      experience: _draft.experience,
                      preferredExperiences: _draft.preferredExperiences,
                      lessExploredOnly: _draft.lessExploredOnly,
                    ),
                  ),
                ),
                if (_draft.distance != null)
                  DropdownButtonFormField<String>(
                    key: ValueKey(_draft.originDistrictId),
                    initialValue: _draft.originDistrictId,
                    isExpanded: true,
                    menuMaxHeight: 320,
                    decoration: const InputDecoration(
                      labelText: 'Starting district',
                    ),
                    items: [
                      for (final district in NepalDistrictDirectory.districts)
                        DropdownMenuItem(
                          value: district.id,
                          child: Text(district.name),
                        ),
                    ],
                    validator: (value) =>
                        value == null ? 'Choose a starting district.' : null,
                    onChanged: (origin) => setState(
                      () => _draft = RecommendationFilters(
                        distance: _draft.distance,
                        originDistrictId: origin,
                        season: _draft.season,
                        experience: _draft.experience,
                        preferredExperiences: _draft.preferredExperiences,
                        lessExploredOnly: _draft.lessExploredOnly,
                      ),
                    ),
                  ),
                const SizedBox(height: AppSpace.gutter),
                Text('Season', style: _heading(context, 17)),
                _choices(
                  selected: _draft.season,
                  options: RecommendationSeason.values,
                  anyLabel: 'Any season',
                  onSelect: (season) => setState(
                    () => _draft = RecommendationFilters(
                      distance: _draft.distance,
                      originDistrictId: _draft.originDistrictId,
                      season: season,
                      experience: _draft.experience,
                      preferredExperiences: _draft.preferredExperiences,
                      lessExploredOnly: _draft.lessExploredOnly,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpace.gutter),
                SwitchListTile.adaptive(
                  key: const Key('less-explored-only-switch'),
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Less-explored districts only'),
                  subtitle: const Text(
                    'Keep only districts with the MyYatra less-explored label.',
                  ),
                  value: _draft.lessExploredOnly,
                  onChanged: (value) => setState(
                    () => _draft = _draft.withLessExploredOnly(value),
                  ),
                ),
                const SizedBox(height: AppSpace.gutter),
                ElevatedButton(
                  style: AppTheme.primaryButton,
                  onPressed: _apply,
                  child: const Text('Apply Filters'),
                ),
                Wrap(
                  alignment: WrapAlignment.center,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context, widget.saved),
                      child: const Text('Reset to saved preferences'),
                    ),
                    TextButton(
                      onPressed: () =>
                          Navigator.pop(context, const RecommendationFilters()),
                      child: const Text('Clear All'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _choices<T extends Enum>({
    required T? selected,
    required List<T> options,
    required String anyLabel,
    required ValueChanged<T?> onSelect,
  }) => Wrap(
    spacing: AppSpace.compact,
    children: [
      for (final option in <T?>[null, ...options])
        ShowcaseFilterChip(
          label: option == null
              ? anyLabel
              : '${option.name[0].toUpperCase()}${option.name.substring(1)}',
          selected: selected == option,
          selectedColor: Theme.of(context).colorScheme.primary,
          onSelected: (_) => onSelect(option),
        ),
    ],
  );
}
