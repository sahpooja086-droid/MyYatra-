import 'package:flutter/material.dart';

import '../../models/travel_habits_model.dart';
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

class TravelHabitsScreen extends StatefulWidget {
  const TravelHabitsScreen({super.key, this.service});

  final TravelHabitsService? service;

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
    setState(() => _isLoading = true);
    try {
      await _service.save(
        TravelHabitsModel(
          travelFrequency: _frequency!,
          travelStyle: _style!,
          usualCompanions: _companions!,
        ),
      );
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Travel habits saved'),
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
    return AppSectionScaffold(
      title: 'Travel habits',
      body: _buildBody(),
    );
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
        Text('Your Travel Habits', style: authHeadingStyle(fontSize: 28)),
        const SizedBox(height: 8),
        const Text(
          'Tell us how you like to travel so your recommendations fit you.',
          style: TextStyle(color: AuthPalette.mutedText, fontSize: 15),
        ),
        const SizedBox(height: 18),
        _HabitSection(
          title: 'Travel Frequency',
          options: travelFrequencyOptions,
          selected: _frequency,
          onSelected: (value) => setState(() => _frequency = value),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          title: 'Travel Style',
          options: travelStyleOptions,
          selected: _style,
          onSelected: (value) => setState(() => _style = value),
        ),
        const SizedBox(height: 14),
        _HabitSection(
          title: 'Usual Companions',
          options: usualCompanionsOptions,
          selected: _companions,
          onSelected: (value) => setState(() => _companions = value),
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
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AuthPalette.ink,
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
                    selectedColor: AuthPalette.maroon,
                    labelStyle: TextStyle(
                      color: selected == option
                          ? Colors.white
                          : AuthPalette.ink,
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
