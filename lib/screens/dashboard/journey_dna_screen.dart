import 'package:flutter/material.dart';

import '../../models/district_model.dart';
import '../../models/journey_dna.dart';
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart' show authHeadingStyle;

class JourneyDnaScreen extends StatefulWidget {
  const JourneyDnaScreen({
    super.key,
    this.watchVisited,
    this.watchDistricts,
    this.preferences = const JourneyDnaPreferences(),
    this.activityCategories = const [],
  });

  final Stream<Set<String>> Function()? watchVisited;
  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final JourneyDnaPreferences preferences;
  final Iterable<String> activityCategories;

  @override
  State<JourneyDnaScreen> createState() => _JourneyDnaScreenState();
}

class _JourneyDnaScreenState extends State<JourneyDnaScreen> {
  late var _visits = widget.watchVisited?.call();
  late var _districts = widget.watchDistricts?.call();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(title: const Text('Journey DNA')),
      body: SafeArea(
        child: StreamBuilder<Set<String>>(
          stream: _visits,
          builder: (context, visits) {
            return StreamBuilder<List<DistrictModel>>(
              stream: _districts,
              builder: (context, districts) {
                if (visits.hasError) return _retry();
                if (_visits != null && !visits.hasData) return _loading();
                final ids = visits.data ?? const <String>{};
                if (ids.isNotEmpty && _districts != null) {
                  if (districts.hasError) return _retry();
                  if (!districts.hasData) return _loading();
                }
                return _result(ids, districts.data ?? const []);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _loading() => ListView(
    padding: _pagePadding,
    children: const [
      _SummaryCard(
        title: 'Preparing your Journey DNA',
        description: 'Loading your travel history.',
        leading: SizedBox.square(
          dimension: 22,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.maroon,
          ),
        ),
      ),
    ],
  );

  Widget _retry() => ListView(
    padding: _pagePadding,
    children: [
      _SummaryCard(
        title: 'Journey DNA could not load',
        description: 'Try loading your travel history again.',
        action: TextButton(
          onPressed: () => setState(() {
            _visits = widget.watchVisited?.call();
            _districts = widget.watchDistricts?.call();
          }),
          child: const Text('Retry'),
        ),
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

  Widget _result(Set<String> ids, List<DistrictModel> districts) {
    final dna = JourneyDna.score(
      preferences: widget.preferences,
      visitedDistrictIds: ids,
      districts: districts,
      activityCategories: widget.activityCategories,
    );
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
          leading: const Icon(Icons.biotech_outlined, color: AppColors.maroon),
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
      ],
    );
  }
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
      color: AppColors.rose,
      border: Border.all(color: AppColors.fieldBorder),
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
        Text(description, style: const TextStyle(color: AppColors.mutedText)),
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
      color: dominant ? AppColors.rose : AppColors.surface,
      border: Border.all(
        color: dominant ? AppColors.maroon : AppColors.fieldBorder,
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
            color: dominant ? AppColors.maroon : AppColors.mutedText,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (dominant) ...[
          const SizedBox(height: AppSpace.compact),
          const Text('Leading category', style: AppType.caption),
        ],
      ],
    ),
  );
}
