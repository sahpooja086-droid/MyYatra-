import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/journey_models.dart';
import '../../services/insights_service.dart';
import '../../services/gap_summary_service.dart';
import '../auth/auth_widgets.dart';
import '../common/app_ui.dart';

class JourneyInsightsScreen extends StatefulWidget {
  const JourneyInsightsScreen({
    super.key,
    this.initialIndex = 0,
    this.service,
    this.onAddVisitedDistricts,
  });

  final int initialIndex;
  final TravelInsightsService? service;
  final VoidCallback? onAddVisitedDistricts;

  @override
  State<JourneyInsightsScreen> createState() => _JourneyInsightsScreenState();
}

class _JourneyInsightsScreenState extends State<JourneyInsightsScreen> {
  late final TravelInsightsService _service =
      widget.service ?? TravelInsightsService();
  late Stream<TravelInsights?> _insights = _service.watchSaved();
  TravelInsights? _calculatedInsights;
  Object? _loadError;
  Timer? _initialLoadTimer;
  bool _initialSnapshotReceived = false;
  bool _missingSnapshotHandled = false;
  bool _recalculating = false;
  bool _initialRefreshComplete = false;
  int _recalculationVersion = 0;
  String? _gapSummary;
  GapAnalysisModel? _summarizedGaps;

  @override
  void initState() {
    super.initState();
    _startInitialLoadTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _recalculating) return;
      setState(() => _recalculating = true);
      _recalculate();
    });
  }

  void _startInitialLoadTimer() {
    _initialLoadTimer?.cancel();
    _initialSnapshotReceived = false;
    _initialLoadTimer = Timer(const Duration(seconds: 25), () {
      if (!mounted || _initialSnapshotReceived) return;
      setState(() {
        _loadError = TimeoutException(
          'Journey insights did not respond. Check your connection and retry.',
        );
      });
    });
  }

  void _reload() {
    setState(() {
      _insights = _service.watchSaved();
      _calculatedInsights = null;
      _loadError = null;
      _missingSnapshotHandled = false;
      _recalculating = true;
      _initialRefreshComplete = false;
      _gapSummary = null;
      _summarizedGaps = null;
    });
    _startInitialLoadTimer();
    _recalculate();
  }

  Future<void> _recalculate() async {
    final version = ++_recalculationVersion;
    try {
      final insights = await _service.recalculate();
      if (!mounted || version != _recalculationVersion) return;
      setState(() {
        _calculatedInsights = insights;
        _loadError = null;
        _recalculating = false;
        _initialRefreshComplete = true;
        _gapSummary = GapSummaryService.templateFor(insights.gapAnalysis);
        _summarizedGaps = insights.gapAnalysis;
      });
      GapSummary summary;
      try {
        summary = await _service.explainGaps(insights.gapAnalysis);
      } on Object {
        return;
      }
      if (!mounted || version != _recalculationVersion) return;
      setState(() => _gapSummary = summary.text);
    } on Object catch (error) {
      if (!mounted || version != _recalculationVersion) return;
      setState(() {
        _loadError = error;
        _recalculating = false;
      });
    }
  }

  void _handleStreamSnapshot(AsyncSnapshot<TravelInsights?> snapshot) {
    if (snapshot.hasError ||
        snapshot.connectionState == ConnectionState.active) {
      _initialSnapshotReceived = true;
      _initialLoadTimer?.cancel();
    }
    if (snapshot.connectionState == ConnectionState.active &&
        !snapshot.hasData &&
        !_missingSnapshotHandled &&
        !_recalculating) {
      _missingSnapshotHandled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _recalculating || _calculatedInsights != null) return;
        setState(() {
          _recalculating = true;
          _loadError = null;
        });
        _recalculate();
      });
    }
  }

  String _errorMessage(Object error) {
    if (error is FirebaseException) {
      return 'Journey insights could not be loaded (${error.code}). Check your '
          'connection and access, then retry.';
    }
    if (error is TimeoutException) {
      return error.message ?? 'Journey insights took too long to load.';
    }
    return error.toString();
  }

  @override
  void dispose() {
    _initialLoadTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialIndex,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: AppBar(
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Theme.of(context).colorScheme.onPrimary,
          title: const Text('Journey insights'),
          actions: [
            IconButton(
              tooltip: 'Refresh insights',
              onPressed: _reload,
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: const TabBar(
            indicatorColor: Colors.white,
            labelColor: Colors.white,
            unselectedLabelColor: Color(0xFFE8C9D3),
            tabs: [
              Tab(text: 'DNA'),
              Tab(text: 'Gaps'),
              Tab(text: 'Ideas'),
            ],
          ),
        ),
        body: StreamBuilder<TravelInsights?>(
          stream: _insights,
          builder: (context, snapshot) {
            _handleStreamSnapshot(snapshot);
            if (snapshot.hasError) {
              return _LoadFailure(
                message: _errorMessage(snapshot.error!),
                onRetry: _reload,
              );
            }
            if (_loadError != null) {
              return _LoadFailure(
                message: _errorMessage(_loadError!),
                onRetry: _reload,
              );
            }
            if (_recalculating || !_initialRefreshComplete) {
              return const Center(child: CircularProgressIndicator());
            }
            final insights = _calculatedInsights;
            if (insights == null) {
              if (snapshot.connectionState == ConnectionState.done) {
                return const AppEmptyState(
                  icon: Icons.insights_outlined,
                  title: 'Journey DNA is not available yet',
                  message: 'Refresh after your insights have been calculated.',
                );
              }
              return const Center(child: CircularProgressIndicator());
            }
            return TabBarView(
              children: [
                _DnaTab(
                  dna: insights.dna,
                  scores: insights.dnaScores,
                  updatedAt: insights.updatedAt,
                ),
                _GapTab(
                  gaps: insights.gapAnalysis,
                  updatedAt: insights.updatedAt,
                  summary: _summaryFor(insights.gapAnalysis),
                  onAddVisitedDistricts: widget.onAddVisitedDistricts,
                ),
                _IdeasTab(recommendations: insights.recommendations),
              ],
            );
          },
        ),
      ),
    );
  }

  String _summaryFor(GapAnalysisModel gaps) {
    final previous = _summarizedGaps;
    if (previous != null &&
        previous.recordedVisits == gaps.recordedVisits &&
        previous.lowVisitThreshold == gaps.lowVisitThreshold &&
        _sameCounts(
          previous.experienceVisitCounts,
          gaps.experienceVisitCounts,
        ) &&
        _gapSummary != null) {
      return _gapSummary!;
    }
    return GapSummaryService.templateFor(gaps);
  }

  bool _sameCounts(Map<String, int>? first, Map<String, int>? second) {
    if (identical(first, second)) return true;
    if (first == null || second == null || first.length != second.length) {
      return false;
    }
    return first.entries.every((entry) => second[entry.key] == entry.value);
  }
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 36),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DnaTab extends StatelessWidget {
  const _DnaTab({
    required this.dna,
    required this.scores,
    required this.updatedAt,
  });

  final JourneyDnaModel dna;
  final Map<String, int> scores;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final categories = NepalDistrictDirectory.experienceCategories;
    final maximum = categories.fold<int>(
      0,
      (current, category) =>
          (scores[category] ?? 0) > current ? scores[category]! : current,
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _PrivacyNote(),
        const SizedBox(height: 12),
        Card(
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your Journey DNA',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  dna.summary.isEmpty
                      ? 'Add a visit, activity, or preference to build your DNA.'
                      : dna.summary,
                  style: const TextStyle(height: 1.4),
                ),
                if (dna.traits.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final trait in dna.traits) AppInfoChip(label: trait),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  children: [
                    Icon(
                      Icons.schedule,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        lastUpdatedLabel(updatedAt),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        ...[
          const SizedBox(height: 16),
          Text(
            'DNA chart',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (final category in categories)
                    _ScoreBar(
                      label: category == 'Religious/Spiritual'
                          ? 'Religious / Spiritual'
                          : category,
                      value: scores[category],
                      maximum: maximum,
                    ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Your scores use interests, habits, visited districts, completed '
          'journeys and activities. Journal entries and photo captions also '
          'help suggest where to go next.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

class _ScoreBar extends StatelessWidget {
  const _ScoreBar({
    required this.label,
    required this.value,
    required this.maximum,
  });

  final String label;
  final int? value;
  final int maximum;

  @override
  Widget build(BuildContext context) {
    final fraction = value == null || maximum == 0 ? 0.0 : value! / maximum;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                value == null
                    ? 'Not scored'
                    : '$value ${value == 1 ? 'point' : 'points'}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              backgroundColor: const Color(0xFFF0E4E8),
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}

class _GapTab extends StatelessWidget {
  const _GapTab({
    required this.gaps,
    required this.updatedAt,
    required this.summary,
    this.onAddVisitedDistricts,
  });

  final GapAnalysisModel gaps;
  final DateTime? updatedAt;
  final String summary;
  final VoidCallback? onAddVisitedDistricts;

  @override
  Widget build(BuildContext context) {
    final coverage = gaps.coveragePercent.clamp(0, 100);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _PrivacyNote(),
        const SizedBox(height: 12),
        Card(
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your travel gaps, explained',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                Text(summary, style: const TextStyle(height: 1.4)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$coverage% district coverage',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: coverage / 100,
                    minHeight: 12,
                    backgroundColor: const Color(0xFFF0E4E8),
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'You have recorded visits in ${gaps.visitedDistricts} of '
                  '${gaps.targetDistricts} published districts.',
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Icon(
                      Icons.schedule,
                      size: 16,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        lastUpdatedLabel(updatedAt),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                if (gaps.missingExperienceTypes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Text(
                    'Experience types not covered yet',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final type in gaps.missingExperienceTypes)
                        AppInfoChip(label: type),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (gaps.recordedVisits == 0) ...[
          Card(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Add visited districts first',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Your experience chart will appear after you record a visit.',
                  ),
                  if (onAddVisitedDistricts != null) ...[
                    const SizedBox(height: 8),
                    TextButton.icon(
                      onPressed: onAddVisitedDistricts,
                      icon: const Icon(Icons.add_location_alt_outlined),
                      label: const Text('Add visited districts'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ] else if (gaps.experienceVisitCounts == null) ...[
          Card(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Experience category counts are not available in this saved insight yet. Refresh insights to calculate them.',
              ),
            ),
          ),
        ] else ...[
          _ExperienceCategoryGapChart(counts: gaps.experienceVisitCounts!),
          const SizedBox(height: 12),
          _ExperienceGapsCard(
            counts: gaps.experienceVisitCounts!,
            threshold: gaps.lowVisitThreshold,
          ),
        ],
        const SizedBox(height: 12),
        if (gaps.targetDistricts == 0)
          const Text('No published districts are available yet.')
        else if (gaps.unvisitedDistricts.isEmpty)
          const Text('You have covered every published district.')
        else ...[
          const Text(
            'Districts not visited yet',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          Text(
            gaps.unvisitedDistricts.join(', '),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ],
      ],
    );
  }
}

class _ExperienceCategoryGapChart extends StatelessWidget {
  const _ExperienceCategoryGapChart({required this.counts});

  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final maximum = counts.values.fold<int>(0, (a, b) => a > b ? a : b);
    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Explored vs unexplored experiences',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            for (final category in NepalDistrictDirectory.experienceCategories)
              _ExperienceVisitBar(
                key: ValueKey('gap-experience-$category'),
                category: category,
                count: counts[category] ?? 0,
                maximum: maximum,
              ),
          ],
        ),
      ),
    );
  }
}

class _ExperienceVisitBar extends StatelessWidget {
  const _ExperienceVisitBar({
    super.key,
    required this.category,
    required this.count,
    required this.maximum,
  });

  final String category;
  final int count;
  final int maximum;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                category == 'Religious/Spiritual'
                    ? 'Religious / Spiritual'
                    : category,
              ),
            ),
            Text('$count ${count == 1 ? 'visit' : 'visits'}'),
            const SizedBox(width: 8),
            Text(count == 0 ? 'Unexplored' : 'Explored'),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: maximum == 0 ? 0 : count / maximum,
            minHeight: 8,
            backgroundColor: const Color(0xFFF0E4E8),
            color: count == 0
                ? Theme.of(context).colorScheme.onSurfaceVariant
                : Theme.of(context).colorScheme.primary,
          ),
        ),
      ],
    ),
  );
}

class _ExperienceGapsCard extends StatelessWidget {
  const _ExperienceGapsCard({required this.counts, required this.threshold});

  final Map<String, int> counts;
  final int threshold;

  @override
  Widget build(BuildContext context) {
    final gaps = [
      for (final category in NepalDistrictDirectory.experienceCategories)
        if ((counts[category] ?? 0) <= threshold) category,
    ];
    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your Experience Gaps',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            if (gaps.isEmpty)
              const Text(
                'You have explored each experience type enough to broaden your mix.',
              )
            else
              for (final category in gaps)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.lightbulb_outline,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    category == 'Religious/Spiritual'
                        ? 'Religious / Spiritual'
                        : category,
                  ),
                  subtitle: Text(
                    (counts[category] ?? 0) == 0
                        ? 'You have not recorded a visit in this experience type yet.'
                        : 'Only ${counts[category]} recorded ${counts[category] == 1 ? 'visit' : 'visits'} so far; try another to broaden your experience.',
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _IdeasTab extends StatelessWidget {
  const _IdeasTab({required this.recommendations});

  final List<RecommendationModel> recommendations;

  @override
  Widget build(BuildContext context) {
    if (recommendations.isEmpty) {
      return const AppEmptyState(
        icon: Icons.explore_outlined,
        title: 'No new ideas right now',
        message: 'Visit more places or add journal entries to get suggestions.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: recommendations.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final idea = recommendations[index];
        return Card(
          color: Theme.of(context).colorScheme.surface,
          child: ListTile(
            leading: const Icon(Icons.explore, color: AuthPalette.purple),
            title: Text(
              idea.title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(idea.reason),
            trailing: AppInfoChip(label: idea.experienceType),
          ),
        );
      },
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF4EDF8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCCBE6)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.lock_outline,
            color: Theme.of(context).colorScheme.primary,
            size: 20,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Insights are calculated for you only. Other users cannot see '
              'your DNA, gaps, or suggestions.',
              style: TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}
