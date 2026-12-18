import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../models/recommendation_filters.dart';
import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/less_explored_label.dart';

/// Trip-specific selections remain local to this route and never save to profile.
class YatraPlannerScreen extends StatefulWidget {
  const YatraPlannerScreen({
    super.key,
    required this.watchRanked,
    this.onOpenDistrict,
  });

  final WatchRankedRecommendations? watchRanked;
  final ValueChanged<DistrictModel>? onOpenDistrict;

  @override
  State<YatraPlannerScreen> createState() => _YatraPlannerScreenState();
}

class _YatraPlannerScreenState extends State<YatraPlannerScreen> {
  String? _origin;
  String? _experience;
  RecommendationSeason? _season;
  bool _search = false;
  Stream<List<RankedRecommendation>>? _tripResults;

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
    backgroundColor: AppColors.cream,
    appBar: AppBar(title: const Text('Plan Your Yatra')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Plan your next journey',
            style: ShowcaseTheme.heading(size: 26)
                .copyWith(color: AppColors.maroon),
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
              'The starting district is excluded from destinations. Distance ranking is unavailable without verified route or coordinate data.',
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _experience,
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
                        onPressed: () => setState(() {}),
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
