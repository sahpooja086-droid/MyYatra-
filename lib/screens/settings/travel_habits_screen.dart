import 'package:flutter/material.dart';

import '../../models/travel_habits_model.dart';
import '../../models/user_profile.dart' show supportedTravelInterests;
import '../../services/insights_service.dart';
import '../../services/travel_habits_service.dart';
import '../auth/auth_widgets.dart';
import '../common/app_ui.dart';

const List<String> travelFrequencyOptions = [
  'Frequently',
  'Occasionally',
  'Rarely',
];

const List<String> travelStyleOptions = [
  'Adventure',
  'Cultural',
  'Relaxation',
  'Historical',
  'Nature',
];

const List<String> usualCompanionsOptions = [
  'Family',
  'Friends',
  'Others',
  'Solo',
];

const List<String> travelInterestOptions = supportedTravelInterests;

const List<String> travelBudgetOptions = ['Budget', 'Moderate', 'Luxury'];

const List<String> travelDistanceOptions = [
  'Nearby',
  'Medium distance',
  'Long distance',
];

const List<String> travelSeasonOptions = [
  'Spring',
  'Summer',
  'Autumn',
  'Winter',
];

String? _canonicalInterest(String interest) {
  if (interest == 'History') return 'Historical';
  return travelInterestOptions.contains(interest) ? interest : null;
}

class TravelHabitsScreen extends StatefulWidget {
  const TravelHabitsScreen({
    super.key,
    this.service,
    this.recalculatePreferences,
  });

  final TravelHabitsService? service;
  final Future<void> Function()? recalculatePreferences;

  @override
  State<TravelHabitsScreen> createState() => _TravelHabitsScreenState();
}

class _TravelHabitsScreenState extends State<TravelHabitsScreen> {
  late final TravelHabitsService _service =
      widget.service ?? FirestoreTravelHabitsService();

  bool _isLoading = true;
  String? _loadError;
  String? _frequency;
  String? _style;
  String? _companions;
  final Set<String> _interests = {};
  String? _budget;
  TravelHabitsModel? _plannerPreferences;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final habits = await _service.load();
      if (!mounted) return;
      setState(() {
        _frequency = habits?.travelFrequency;
        _style = habits?.travelStyle;
        _companions = habits?.usualCompanions;
        _interests
          ..clear()
          ..addAll(
            (habits?.interests ?? const [])
                .map(_canonicalInterest)
                .whereType<String>(),
          );
        _budget = habits?.budget;
        _plannerPreferences = habits;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _isLoading = false;
      });
    }
  }

  bool get _isComplete =>
      _frequency != null && _style != null && _companions != null;

  Future<void> _save() async {
    if (!_isComplete) return;
    if (_interests.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Choose at least one travel interest to continue.'),
          backgroundColor: AuthPalette.errorText,
        ),
      );
      return;
    }
    setState(() => _isLoading = true);
    try {
      final planner = _plannerPreferences;
      await _service.save(
        TravelHabitsModel(
          travelFrequency: _frequency!,
          travelStyle: _style!,
          usualCompanions: _companions!,
          interests: _interests.toList(growable: false),
          budget: _budget,
          distance: planner?.distance,
          season: planner?.season,
          budgetMinimumNpr: planner?.budgetMinimumNpr,
          budgetMaximumNpr: planner?.budgetMaximumNpr,
          startingDistrictId: planner?.startingDistrictId,
        ),
      );
      if (!mounted) return;
      setState(() => _isLoading = false);
      final recalculate = widget.recalculatePreferences;
      if (recalculate != null) {
        await recalculate();
      } else {
        final habitsService = _service;
        await TravelProfileSync.instance.refreshNow(
          auth: habitsService is FirestoreTravelHabitsService
              ? habitsService.auth
              : null,
          firestore: habitsService is FirestoreTravelHabitsService
              ? habitsService.firestore
              : null,
        );
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Preferences saved'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AuthPalette.errorText,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppSectionScaffold(title: 'Edit preferences', body: _buildBody());
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return AppErrorView(message: _loadError!);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
      children: [
        Text(
          'Edit your travel preferences',
          style: authHeadingStyle(fontSize: 28),
        ),
        const SizedBox(height: 8),
        Text(
          'Tell us how you like to travel so your recommendations fit you.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 18),
        _MultiChoiceSection(
          key: const ValueKey('interests-section'),
          title: 'Interests',
          options: travelInterestOptions,
          selected: _interests,
          onToggled: (value) => setState(() {
            if (!_interests.remove(value)) {
              _interests.add(value);
            }
          }),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          key: const ValueKey('frequency-section'),
          title: 'Travel Frequency',
          options: travelFrequencyOptions,
          selected: _frequency,
          onSelected: (value) => setState(() => _frequency = value),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          key: const ValueKey('style-section'),
          title: 'Travel Style',
          options: travelStyleOptions,
          selected: _style,
          onSelected: (value) => setState(() => _style = value),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          key: const ValueKey('companions-section'),
          title: 'Usual Companions',
          options: usualCompanionsOptions,
          selected: _companions,
          onSelected: (value) => setState(() => _companions = value),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          key: const ValueKey('budget-section'),
          title: 'Budget',
          options: travelBudgetOptions,
          selected: _budget,
          onSelected: (value) => setState(() => _budget = value),
        ),
        const SizedBox(height: 24),
        AuthPrimaryButton(
          label: 'Save',
          isLoading: _isLoading,
          onPressed: _isComplete ? _save : () {},
        ),
      ],
    );
  }
}

class _HabitSection extends StatelessWidget {
  const _HabitSection({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final String title;
  final List<String> options;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in options)
                  ChoiceChip(
                    label: Text(option),
                    selected: selected == option,
                    onSelected: (_) => onSelected(option),
                    selectedColor: Theme.of(context).colorScheme.primary,
                    labelStyle: TextStyle(
                      color: selected == option
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MultiChoiceSection extends StatelessWidget {
  const _MultiChoiceSection({
    super.key,
    required this.title,
    required this.options,
    required this.selected,
    required this.onToggled,
  });

  final String title;
  final List<String> options;
  final Set<String> selected;
  final ValueChanged<String> onToggled;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final option in options)
                  FilterChip(
                    label: Text(option),
                    selected: selected.contains(option),
                    onSelected: (_) => onToggled(option),
                    selectedColor: Theme.of(context).colorScheme.primary,
                    labelStyle: TextStyle(
                      color: selected.contains(option)
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
