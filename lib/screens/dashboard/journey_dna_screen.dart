import 'package:flutter/material.dart';

import '../../models/district_model.dart';
import '../../models/journey_dna.dart';
import '../../models/place_model.dart';
import '../../models/visit_model.dart';
import '../../services/journey_dna_service.dart';
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart' show authHeadingStyle;
import '../common/app_ui.dart' show lastUpdatedLabel;

class JourneyDnaScreen extends StatefulWidget {
  const JourneyDnaScreen({
    super.key,
    this.service,
    this.watchVisited,
    this.watchVisits,
    this.watchDistricts,
    this.watchPlaces,
    this.watchStoredScores,
    this.preferences = const JourneyDnaPreferences(),
    this.activityCategories = const [],
  });

  final JourneyDnaService? service;
  final Stream<Set<String>> Function()? watchVisited;
  final Stream<List<VisitModel>> Function()? watchVisits;
  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final Stream<List<PlaceModel>> Function()? watchPlaces;
  final Stream<Map<String, int>?> Function()? watchStoredScores;
  final JourneyDnaPreferences preferences;
  final Iterable<String> activityCategories;

  @override
  State<JourneyDnaScreen> createState() => _JourneyDnaScreenState();
}

class _JourneyDnaScreenState extends State<JourneyDnaScreen> {
  late final _dna =
      widget.service ??
      JourneyDnaService(
        watchVisited: widget.watchVisited,
        watchVisits: widget.watchVisits,
        watchDistricts: widget.watchDistricts,
        watchPlaces: widget.watchPlaces,
        preferences: widget.preferences,
        activityCategories: widget.activityCategories,
      );
  late final Stream<Map<String, int>?>? _storedScores = widget.watchStoredScores
      ?.call();

  @override
  void initState() {
    super.initState();
    _dna.start();
  }

  @override
  void dispose() {
    if (widget.service == null) _dna.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Journey DNA')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _dna,
          builder: (context, child) {
            final result = _dna.result;
            if (result != null) return _result(result);
            return _dna.hasError ? _retry() : _loading();
          },
        ),
      ),
    );
  }

  Widget _loading() => ListView(
    padding: _pagePadding,
    children: [
      _SummaryCard(
        title: _dna.travelerType ?? 'Preparing your Journey DNA',
        description: _dna.travelerType == null
            ? 'Loading your travel history.'
            : 'Last saved result. Loading your travel history.',
        leading: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    ],
  );

  Widget _retry() => ListView(
    padding: _pagePadding,
    children: [
      _SummaryCard(
        title: _dna.travelerType ?? 'Journey DNA could not load',
        description: 'Try loading your travel history again.',
        action: TextButton(onPressed: _dna.retry, child: const Text('Retry')),
      ),
    ],
  );

  static const _pagePadding = EdgeInsets.fromLTRB(
    AppSpace.gutter,
    AppSpace.section,
    AppSpace.gutter,
    AppSpace.section,
  );

  static const _categoryLabels = {
    'Nature': 'Nature',
    'Culture': 'Culture',
    'Adventure': 'Adventure',
    'Food': 'Food',
    'Historical': 'History',
    'Religious/Spiritual': 'Spiritual',
  };

  Widget _result(JourneyDna dna) {
    final explanation = switch (dna.basis) {
      JourneyDnaBasis.travelHistory =>
        'Your travel history contributes to this result.',
      JourneyDnaBasis.preferencesOnly => 'Based on your preferences only.',
      JourneyDnaBasis.insufficientData => 'Your traveler type will appear when enough travel or preference data is available.',
    };
    final categories = _categoryLabels.entries.toList();
    return ListView(
      padding: _pagePadding,
      children: [
        _SummaryCard(
          title: dna.travelerType ?? 'Journey DNA unavailable',
          description: explanation,
          leading: Icon(
            Icons.biotech_outlined,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: AppSpace.compact),
        _UpdatedLabel(updatedAt: _dna.lastUpdatedAt),
        if (_dna.hasSaveError)
          ListTile(
            title: const Text('Journey DNA could not be saved'),
            trailing: TextButton(
              onPressed: _dna.retrySave,
              child: const Text('Retry save'),
            ),
          ),
        if (dna.travelerType != null) ...[
          const SizedBox(height: AppSpace.section),
          Text('Experience scores', style: authHeadingStyle(fontSize: 24)),
          const SizedBox(height: AppSpace.gap),
          for (var row = 0; row < categories.length; row += 2) ...[
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, category)
                      in categories.skip(row).take(2).indexed) ...[
                    if (index > 0) const SizedBox(width: AppSpace.gap),
                    Expanded(
                      child: _ScoreCard(
                        label: category.value,
                        points: dna.scores[category.key]!,
                        dominant: dna.leadingCategory == category.key,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpace.gap),
          ],
        ],
        const SizedBox(height: AppSpace.section),
        _StoredScoreChart(scores: _storedScores),
      ],
    );
  }
}

class _StoredScoreChart extends StatelessWidget {
  const _StoredScoreChart({required this.scores});

  final Stream<Map<String, int>?>? scores;

  static const _categories = [
    ('Nature', 'Nature'),
    ('Adventure', 'Adventure'),
    ('Culture', 'Culture'),
    ('Food', 'Food'),
    ('Historical', 'Historical'),
    ('Religious/Spiritual', 'Religious / Spiritual'),
  ];

  @override
  Widget build(BuildContext context) {
    final source = scores;
    if (source == null) {
      return const _StoredScoreMessage(
        message: 'Stored category scores are not available.',
      );
    }
    return StreamBuilder<Map<String, int>?>(
      stream: source,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _StoredScoreMessage(
            message: 'Stored category scores could not load.',
            detail: '${snapshot.error}',
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Card(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.all(AppSpace.gutter),
              child: Center(
                child: CircularProgressIndicator(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          );
        }
        final scores = snapshot.data ?? const <String, int>{};
        final maximum = scores.values.fold<int>(
          0,
          (current, value) => value > current ? value : current,
        );
        final highestCategories = maximum <= 0
            ? const <String>[]
            : [
                for (final (key, label) in _categories)
                  if (scores[key] == maximum) label,
              ];
        return Card(
          key: const ValueKey('stored-dna-scores-card'),
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(AppSpace.gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Saved DNA scores', style: authHeadingStyle(fontSize: 20)),
                const SizedBox(height: 4),
                Text(
                  'Points are saved scores. Bars show each score relative to the highest saved category.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: AppSpace.compact),
                if (highestCategories.length == 1)
                  Text('Leading category: ${highestCategories.single}')
                else if (highestCategories.length > 1)
                  Text(
                    'Tied leading categories: ${highestCategories.join(', ')}',
                  ),
                if (scores.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: AppSpace.compact),
                    child: Text('No stored category scores yet.'),
                  ),
                const SizedBox(height: AppSpace.gap),
                for (final (key, label) in _categories)
                  _StoredScoreBar(
                    key: ValueKey('stored-dna-score-$key'),
                    label: label,
                    score: scores[key],
                    maximum: maximum,
                    isLeading:
                        highestCategories.length == 1 && scores[key] == maximum,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StoredScoreBar extends StatelessWidget {
  const _StoredScoreBar({
    super.key,
    required this.label,
    required this.score,
    required this.maximum,
    required this.isLeading,
  });

  final String label;
  final int? score;
  final int maximum;
  final bool isLeading;

  @override
  Widget build(BuildContext context) {
    final value = score;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: isLeading
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.onSurface,
                    fontWeight: isLeading ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: AppSpace.compact),
              Text(
                value == null
                    ? 'Not scored'
                    : '$value ${value == 1 ? 'point' : 'points'}',
                style: TextStyle(
                  color: isLeading
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: value == null || maximum <= 0 ? 0 : value / maximum,
            minHeight: 8,
            color: isLeading
                ? Theme.of(context).colorScheme.primary
                : AppColors.purple,
            backgroundColor: Theme.of(context).colorScheme.primaryContainer,
            borderRadius: BorderRadius.circular(6),
          ),
        ],
      ),
    );
  }
}

class _StoredScoreMessage extends StatelessWidget {
  const _StoredScoreMessage({required this.message, this.detail});

  final String message;
  final String? detail;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.surface,
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.gutter),
      child: Text(detail == null ? message : '$message\n$detail'),
    ),
  );
}

class _UpdatedLabel extends StatelessWidget {
  const _UpdatedLabel({required this.updatedAt});

  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) => Row(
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
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.description,
    this.leading,
    this.action,
  });

  final String title;
  final String description;
  final Widget? leading;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpace.section),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primaryContainer,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      borderRadius: AppShape.card,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (leading case final icon?) ...[
          icon,
          const SizedBox(height: AppSpace.gap),
        ],
        Text(title, style: authHeadingStyle(fontSize: 30)),
        const SizedBox(height: AppSpace.compact),
        Text(
          description,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        ?action,
      ],
    ),
  );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.label,
    required this.points,
    required this.dominant,
  });

  final String label;
  final int points;
  final bool dominant;

  @override
  Widget build(BuildContext context) => Container(
    key: ValueKey('journey-score-$label'),
    padding: const EdgeInsets.all(AppSpace.gutter),
    decoration: BoxDecoration(
      color: dominant
          ? Theme.of(context).colorScheme.primaryContainer
          : Theme.of(context).colorScheme.surface,
      border: Border.all(
        color: dominant
            ? Theme.of(context).colorScheme.primary
            : Theme.of(context).colorScheme.outlineVariant,
        width: dominant ? 2 : 1,
      ),
      borderRadius: AppShape.card,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: authHeadingStyle(fontSize: 19)),
        const SizedBox(height: AppSpace.compact),
        Text(
          '$points ${points == 1 ? 'pt' : 'pts'}',
          style: TextStyle(
            color: dominant
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (dominant) ...[
          const SizedBox(height: AppSpace.compact),
          Text(
            'Leading category',
            style: AppType.caption.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    ),
  );
}
