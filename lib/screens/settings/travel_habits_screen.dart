import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/nepal_district_directory.dart';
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
  String? _distance;
  String? _season;
  String? _startingDistrictId;
  final _minimumBudgetController = TextEditingController();
  final _maximumBudgetController = TextEditingController();
  String? _budgetRangeError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _minimumBudgetController.dispose();
    _maximumBudgetController.dispose();
    super.dispose();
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
        _distance = habits?.distance;
        _season = habits?.season;
        _startingDistrictId = habits?.startingDistrictId;
        _minimumBudgetController.text =
            habits?.budgetMinimumNpr?.toString() ?? '';
        _maximumBudgetController.text =
            habits?.budgetMaximumNpr?.toString() ?? '';
        _budgetRangeError = null;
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

  int? _parseBudget(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    return int.tryParse(trimmed);
  }

  bool _validateBudgetRange() {
    final minimumText = _minimumBudgetController.text.trim();
    final maximumText = _maximumBudgetController.text.trim();
    final minimum = _parseBudget(minimumText);
    final maximum = _parseBudget(maximumText);
    String? error;
    if (minimumText.isNotEmpty && (minimum == null || minimum < 0)) {
      error = 'Enter a nonnegative whole amount for the minimum budget.';
    } else if (maximumText.isNotEmpty && (maximum == null || maximum < 0)) {
      error = 'Enter a nonnegative whole amount for the maximum budget.';
    } else if (minimum != null && maximum != null && minimum > maximum) {
      error = 'Maximum budget must be at least the minimum.';
    }
    setState(() => _budgetRangeError = error);
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error), backgroundColor: AuthPalette.errorText),
      );
      return false;
    }
    return true;
  }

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
    if (!_validateBudgetRange()) return;
    setState(() => _isLoading = true);
    try {
      await _service.save(
        TravelHabitsModel(
          travelFrequency: _frequency!,
          travelStyle: _style!,
          usualCompanions: _companions!,
          interests: _interests.toList(growable: false),
          budget: _budget,
          distance: _distance,
          season: _season,
          budgetMinimumNpr: _parseBudget(_minimumBudgetController.text),
          budgetMaximumNpr: _parseBudget(_maximumBudgetController.text),
          startingDistrictId: _startingDistrictId,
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
        const SizedBox(height: 14),
        Card(
          key: const ValueKey('budget-range-section'),
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Budget range (NPR)',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _minimumBudgetController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Minimum budget',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _maximumBudgetController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'Maximum budget',
                        ),
                      ),
                    ),
                  ],
                ),
                if (_budgetRangeError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _budgetRangeError!,
                      style: const TextStyle(color: AuthPalette.errorText),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          key: const ValueKey('distance-section'),
          title: 'Distance',
          options: travelDistanceOptions,
          selected: _distance,
          onSelected: (value) => setState(() => _distance = value),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          key: const ValueKey('season-section'),
          title: 'Season',
          options: travelSeasonOptions,
          selected: _season,
          onSelected: (value) => setState(() => _season = value),
        ),
        const SizedBox(height: 14),
        Card(
          key: const ValueKey('starting-district-section'),
          color: Theme.of(context).colorScheme.surface,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Starting district',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(_startingDistrictId ?? 'no-starting-district'),
                  initialValue: _startingDistrictId,
                  isExpanded: true,
                  menuMaxHeight: 320,
                  decoration: const InputDecoration(
                    labelText: 'Starting district',
                  ),
                  items: [
                    for (final district in NepalDistrictDirectory.districts)
                      DropdownMenuItem(
                        value: district.id,
                        child: Text(
                          '${district.name} (${district.province})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _startingDistrictId = value),
                ),
                if (_startingDistrictId != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () =>
                          setState(() => _startingDistrictId = null),
                      child: const Text('Clear starting district'),
                    ),
                  ),
              ],
            ),
          ),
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
