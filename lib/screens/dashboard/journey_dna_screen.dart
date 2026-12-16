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
    this.preferences = const JourneyDnaPreferences(),
    this.activityCategories = const [],
  });

  final JourneyDnaService? service;
  final Stream<Set<String>> Function()? watchVisited;
  final Stream<List<VisitModel>> Function()? watchVisits;
  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final Stream<List<PlaceModel>> Function()? watchPlaces;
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
      backgroundColor: AppColors.cream,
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
        leading: const SizedBox.square(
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
          leading: const Icon(Icons.biotech_outlined, color: AppColors.maroon),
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
      ],
    );
  }
}

class _UpdatedLabel extends StatelessWidget {
  const _UpdatedLabel({required this.updatedAt});

  final DateTime? updatedAt;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Icon(Icons.schedule, size: 16, color: AppColors.mutedText),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          lastUpdatedLabel(updatedAt),
          style: const TextStyle(color: AppColors.mutedText, fontSize: 13),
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
