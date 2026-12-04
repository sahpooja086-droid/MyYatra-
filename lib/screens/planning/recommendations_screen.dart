import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/planning_preferences.dart';
import '../../services/recommendation_engine.dart';
import '../auth/auth_widgets.dart';

class RecommendationsScreen extends StatefulWidget {
  const RecommendationsScreen({
    super.key,
    required this.watchPreferences,
    required this.watchResults,
    required this.onChangePreferences,
    required this.onOpenDistrict,
  });

  final Stream<PlanningPreferences?> Function() watchPreferences;
  final Stream<RecommendationResult> Function() watchResults;
  final VoidCallback onChangePreferences;
  final ValueChanged<NepalDistrict> onOpenDistrict;

  @override
  State<RecommendationsScreen> createState() => _RecommendationsScreenState();
}

class _RecommendationsScreenState extends State<RecommendationsScreen> {
  late var _results = widget.watchResults();
  late var _preferences = widget.watchPreferences();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthPalette.cream,
      appBar: AppBar(
        title: const Text('Recommendations'),
        backgroundColor: AuthPalette.maroon,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: StreamBuilder<PlanningPreferences?>(
            stream: _preferences,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _CenteredMessage(
                  message: 'Your preferences could not be loaded.',
                  actionLabel: 'Retry',
                  onPressed: () =>
                      setState(() => _preferences = widget.watchPreferences()),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final preferences = snapshot.data;
              if (preferences == null) {
                return _CenteredMessage(
                  message:
                      'Set your budget, distance, season and starting district '
                      'to see recommendations.',
                  actionLabel: 'Plan my trip',
                  actionKey: const Key('recommendations-plan-button'),
                  onPressed: widget.onChangePreferences,
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                children: [
                  Text('Your next trip', style: authHeadingStyle(fontSize: 30)),
                  const SizedBox(height: 6),
                  Text(
                    'Filtered from a start in ${preferences.startingDistrictName}.',
                    style: const TextStyle(color: AuthPalette.mutedText),
                  ),
                  const SizedBox(height: 16),
                  _PreferenceChips(preferences: preferences),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      key: const Key('recommendations-change-button'),
                      onPressed: widget.onChangePreferences,
                      icon: const Icon(Icons.tune),
                      label: const Text('Change preferences'),
                      style: TextButton.styleFrom(
                        foregroundColor: AuthPalette.maroon,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  StreamBuilder<RecommendationResult>(
                    stream: _results,
                    builder: (context, resultSnapshot) {
                      if (resultSnapshot.hasError) {
                        return _CenteredMessage(
                          message: 'Recommendations could not be loaded.',
                          actionLabel: 'Retry',
                          onPressed: () =>
                              setState(() => _results = widget.watchResults()),
                        );
                      }
                      final result = resultSnapshot.data;
                      if (result == null) {
                        return const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      if (result.isEmpty) {
                        return const Card(
                          color: Colors.white,
                          child: Padding(
                            padding: EdgeInsets.all(20),
                            child: Text(
                              'No districts match these filters yet. Try a '
                              'wider budget or distance, or ask an '
                              'administrator to add cost and season details.',
                            ),
                          ),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            '${result.items.length} districts match',
                            style: const TextStyle(
                              color: AuthPalette.maroon,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final item in result.items)
                            _RecommendationCard(
                              item: item,
                              onOpen: () =>
                                  widget.onOpenDistrict(item.district),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PreferenceChips extends StatelessWidget {
  const _PreferenceChips({required this.preferences});

  final PlanningPreferences preferences;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        Chip(label: Text(preferences.budgetLabel)),
        Chip(label: Text('${preferences.distance.label} reach')),
        Chip(label: Text('${preferences.season.label} season')),
        Chip(label: Text(preferences.startingDistrictName)),
      ],
    );
  }
}

class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({required this.item, required this.onOpen});

  final RecommendedDistrict item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      key: ValueKey('recommendation-${item.district.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.district.name,
                    style: authHeadingStyle(fontSize: 22),
                  ),
                ),
                Text(
                  '~${item.distanceKm.round()} km',
                  style: const TextStyle(color: AuthPalette.maroon),
                ),
              ],
            ),
            Text(
              item.district.province,
              style: const TextStyle(color: AuthPalette.mutedText),
            ),
            if (item.unknownBadges.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final badge in item.unknownBadges)
                    Chip(
                      label: Text(badge),
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFFFFE9C7),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            for (final reason in item.reasons)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text('• $reason'),
              ),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                key: ValueKey('recommendation-view-${item.district.id}'),
                onPressed: onOpen,
                child: const Text('View district'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CenteredMessage extends StatelessWidget {
  const _CenteredMessage({
    required this.message,
    required this.actionLabel,
    required this.onPressed,
    this.actionKey,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onPressed;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.explore_outlined,
            size: 48,
            color: AuthPalette.maroon,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton(
            key: actionKey,
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: AuthPalette.maroon,
              foregroundColor: Colors.white,
            ),
            child: Text(actionLabel),
          ),
        ],
      ),
    );
  }
}
