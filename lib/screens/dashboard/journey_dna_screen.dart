import 'package:flutter/material.dart';

import '../../models/district_model.dart';
import '../../models/journey_dna.dart';
import '../../models/place_model.dart';
import '../../models/visit_model.dart';
import '../../services/journey_dna_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/showcase_widgets.dart';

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
  Widget build(BuildContext context) => ShowcaseTheme(
    child: Scaffold(
      backgroundColor: AppColors.cream,
      appBar: AppBar(
        title: const Text('Journey DNA'),
        backgroundColor: AppColors.cream,
        foregroundColor: AppColors.maroon,
        titleTextStyle: _heading(22),
      ),
      body: ShowcasePaper(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.cream, ShowcaseColors.paperGradient.colors.last],
        ),
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListenableBuilder(
                listenable: _dna,
                builder: (context, _) {
                  final result = _dna.result;
                  return CustomScrollView(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.all(AppSpace.gutter),
                        sliver: SliverList.list(
                          children: [
                            if (result != null)
                              ..._result(result)
                            else
                              _statusCard(),
                          ],
                        ),
                      ),
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              AppSpace.gutter,
                              AppSpace.compact,
                              AppSpace.gutter,
                              AppSpace.gutter,
                            ),
                            child: ShowcaseHimalayanArtwork(height: 94),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _statusCard() {
    final savedType = _dna.travelerType;
    final hasError = _dna.hasError;
    return _SummaryCard(
      title:
          savedType ??
          (hasError
              ? 'Journey DNA could not load'
              : 'Preparing your Journey DNA'),
      description: hasError
          ? (savedType == null
                ? 'Try loading your travel history again.'
                : 'Last saved result. Try loading your travel history again.')
          : (savedType == null
                ? 'Loading your travel history.'
                : 'Last saved result. Loading your travel history.'),
      action: hasError
          ? ElevatedButton(
              style: AppTheme.primaryButton,
              onPressed: _dna.retry,
              child: const Text('Retry'),
            )
          : const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.maroon,
              ),
            ),
    );
  }

  List<Widget> _result(JourneyDna dna) {
    final travelerType = dna.travelerType;
    if (travelerType == null) {
      return const [
        _SummaryCard(
          title: 'Journey DNA unavailable',
          description: 'Your traveler type will appear when enough travel or preference data is available.',
        ),
      ];
    }

    final leader = dna.leadingCategory;
    final category = leader == null
        ? null
        : ShowcaseCategory.fromCatalogKey(leader);
    final explanation = dna.basis == JourneyDnaBasis.preferencesOnly
        ? 'Based on your preferences only.'
        : 'Your travel history contributes to this result.';
    final description = category == null
        ? 'Your scores have no clear leading experience category.'
        : '${category.label} is your highest-scoring travel experience.';
    final insight = category == null
        ? 'New visits or preferences can change which experience categories lead.'
        : '${category.label} contributed ${_points(dna.scores[category.catalogKey]!)} to your Journey DNA.';
    return [
      _SummaryCard(title: travelerType, description: description),
      if (_dna.hasSaveError)
        ListTile(
          title: const Text('Journey DNA could not be saved'),
          trailing: TextButton(
            onPressed: _dna.retrySave,
            child: const Text('Retry save'),
          ),
        ),
      const SizedBox(height: AppSpace.gutter),
      Text('Experience scores', style: _heading(22)),
      const SizedBox(height: AppSpace.gap),
      _ScoreGrid(dna: dna),
      const SizedBox(height: AppSpace.gutter),
      ShowcaseCard(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.lightbulb_outline, color: AppColors.maroon),
            const SizedBox(width: AppSpace.gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your travel insight', style: _heading(17)),
                  const SizedBox(height: 4),
                  Text(insight),
                  const SizedBox(height: 4),
                  Text(
                    explanation,
                    style: const TextStyle(color: AppColors.mutedText),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ];
  }
}

TextStyle _heading(double size) =>
    ShowcaseTheme.heading(size: size).copyWith(color: AppColors.maroon);

String _points(int score) => '$score ${score == 1 ? 'pt' : 'pts'}';

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.title,
    required this.description,
    this.action,
  });

  final String title;
  final String description;
  final Widget? action;

  @override
  Widget build(BuildContext context) => ShowcaseCard(
    child: Column(
      children: [
        Text(title, style: _heading(28), textAlign: TextAlign.center),
        const SizedBox(height: AppSpace.compact),
        Text(description, textAlign: TextAlign.center),
        if (action case final control?) ...[
          const SizedBox(height: AppSpace.gap),
          control,
        ],
      ],
    ),
  );
}

class _ScoreGrid extends StatelessWidget {
  const _ScoreGrid({required this.dna});

  final JourneyDna dna;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      final columns = (constraints.maxWidth / (108 * scale)).floor().clamp(
        1,
        3,
      );
      const gap = AppSpace.compact;
      final categories = ShowcaseCategory.values;
      return Column(
        children: [
          for (var start = 0; start < categories.length; start += columns) ...[
            if (start > 0) const SizedBox(height: gap),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var column = 0; column < columns; column++) ...[
                    if (column > 0) const SizedBox(width: gap),
                    Expanded(
                      child: start + column < categories.length
                          ? _ScoreCard(
                              category: categories[start + column],
                              dna: dna,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({required this.category, required this.dna});

  final ShowcaseCategory category;
  final JourneyDna dna;

  @override
  Widget build(BuildContext context) {
    final isLeader = dna.leadingCategory == category.catalogKey;
    return ShowcaseCard(
      key: ValueKey('journey-score-${category.label}'),
      padding: const EdgeInsets.all(AppSpace.compact),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ShowcaseCategoryIcon(category: category, size: 32),
          const SizedBox(height: 4),
          Text(
            category.label,
            style: _heading(15),
            textAlign: TextAlign.center,
          ),
          Text(
            _points(dna.scores[category.catalogKey]!),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (isLeader)
            const Text(
              'Leading category',
              style: TextStyle(color: AppColors.maroon, fontSize: 10),
              textAlign: TextAlign.center,
            ),
        ],
      ),
    );
  }
}
