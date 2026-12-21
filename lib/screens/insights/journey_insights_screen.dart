import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/journey_models.dart';
import '../../services/insights_service.dart';
import '../auth/auth_widgets.dart';
import '../common/app_ui.dart';

class JourneyInsightsScreen extends StatefulWidget {
  const JourneyInsightsScreen({super.key, this.initialIndex = 0, this.service});

  final int initialIndex;
  final TravelInsightsService? service;

  @override
  State<JourneyInsightsScreen> createState() => _JourneyInsightsScreenState();
}

class _JourneyInsightsScreenState extends State<JourneyInsightsScreen> {
  late final TravelInsightsService _service =
      widget.service ?? TravelInsightsService();
  late Stream<TravelInsights?> _insights = _service.watchSaved();

  void _reload() {
    setState(() {
      _insights = _service.watchSaved();
    });
    _service.recalculate().then<void>((_) {}, onError: (Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialIndex,
      child: Scaffold(
        backgroundColor: AuthPalette.cream,
        appBar: AppBar(
          backgroundColor: AuthPalette.maroon,
          foregroundColor: Colors.white,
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
            if (snapshot.hasError) {
              return AppErrorView(message: snapshot.error.toString());
            }
            if (!snapshot.hasData || snapshot.data == null) {
              if (snapshot.connectionState == ConnectionState.done) {
                return const AppEmptyState(
                  icon: Icons.insights_outlined,
                  title: 'Journey DNA is not available yet',
                  message: 'Refresh after your insights have been calculated.',
                );
              }
              return const Center(child: CircularProgressIndicator());
            }
            final insights = snapshot.data!;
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
                ),
                _IdeasTab(recommendations: insights.recommendations),
              ],
            );
          },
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
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your Journey DNA',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AuthPalette.ink,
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
                    const Icon(
                      Icons.schedule,
                      size: 16,
                      color: AuthPalette.mutedText,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        lastUpdatedLabel(updatedAt),
                        style: const TextStyle(
                          color: AuthPalette.mutedText,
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
          const Text(
            'DNA chart',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: AuthPalette.ink,
            ),
          ),
          const SizedBox(height: 10),
          Card(
            color: Colors.white,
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
        const Text(
          'Your scores use interests, habits, visited districts, completed '
          'journeys and activities. Journal entries and photo captions also '
          'help suggest where to go next.',
          style: TextStyle(color: AuthPalette.mutedText, height: 1.4),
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
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AuthPalette.maroon,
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
              color: AuthPalette.maroon,
            ),
          ),
        ],
      ),
    );
  }
}

class _GapTab extends StatelessWidget {
  const _GapTab({required this.gaps, required this.updatedAt});

  final GapAnalysisModel gaps;
  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) {
    final coverage = gaps.coveragePercent.clamp(0, 100);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _PrivacyNote(),
        const SizedBox(height: 12),
        Card(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$coverage% district coverage',
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: AuthPalette.ink,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: coverage / 100,
                    minHeight: 12,
                    backgroundColor: const Color(0xFFF0E4E8),
                    color: AuthPalette.maroon,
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
                    const Icon(
                      Icons.schedule,
                      size: 16,
                      color: AuthPalette.mutedText,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        lastUpdatedLabel(updatedAt),
                        style: const TextStyle(
                          color: AuthPalette.mutedText,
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
            style: const TextStyle(color: AuthPalette.mutedText, height: 1.4),
          ),
        ],
      ],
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
          color: Colors.white,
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
      child: const Row(
        children: [
          Icon(Icons.lock_outline, color: AuthPalette.maroon, size: 20),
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
