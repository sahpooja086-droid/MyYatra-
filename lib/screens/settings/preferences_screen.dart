import 'package:flutter/material.dart';

import '../../models/travel_habits_model.dart';
import '../../services/travel_habits_service.dart';
import '../auth/auth_widgets.dart';
import '../common/app_ui.dart';

const String noPreferencesMessage =
    'No preferences found. Please update your travel preferences.';

/// Read-only view of the travel preferences the user saved under
/// `users/{uid}/travelHabits/current`.
class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({super.key, this.service, this.onEdit});

  final TravelHabitsService? service;
  final Future<void> Function()? onEdit;

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  late final TravelHabitsService _service =
      widget.service ?? FirestoreTravelHabitsService();

  bool _isLoading = true;
  String? _loadError;
  TravelHabitsModel? _preferences;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final preferences = await _service.load();
      if (!mounted) return;
      setState(() {
        _preferences = preferences;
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

  Future<void> _edit() async {
    final edit = widget.onEdit;
    if (edit == null) return;
    await edit();
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return AppSectionScaffold(
      title: 'Preferences',
      body: _buildBody(),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _isLoading ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
        ),
        if (widget.onEdit != null)
          IconButton(
            tooltip: 'Edit preferences',
            onPressed: _isLoading ? null : _edit,
            icon: const Icon(Icons.edit_outlined),
          ),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_loadError != null) {
      return AppErrorView(message: _loadError!);
    }
    final preferences = _preferences;
    if (preferences == null || !preferences.hasSavedPreferences) {
      return const AppEmptyState(
        icon: Icons.tune_rounded,
        title: 'Preferences',
        message: noPreferencesMessage,
      );
    }
    return _PreferencesBody(preferences: preferences);
  }
}

class _PreferencesBody extends StatelessWidget {
  const _PreferencesBody({required this.preferences});

  final TravelHabitsModel preferences;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth >= 600 ? 24.0 : 16.0;
        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            20,
            horizontalPadding,
            32,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Your Travel Preferences',
                    style: authHeadingStyle(fontSize: 28),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'These are the preferences you saved for your MyYatra '
                    'recommendations.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 15,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _PreferenceCard(
                    icon: Icons.interests_rounded,
                    title: 'Interests',
                    child: _InterestsContent(interests: preferences.interests),
                  ),
                  const SizedBox(height: 14),
                  _PreferenceCard(
                    icon: Icons.luggage_rounded,
                    title: 'Travel Habits',
                    child: Column(
                      children: [
                        _DetailRow(
                          label: 'Travel frequency',
                          value: preferences.travelFrequency,
                        ),
                        _DetailRow(
                          label: 'Travel style',
                          value: preferences.travelStyle,
                        ),
                        _DetailRow(
                          label: 'Usual companions',
                          value: preferences.usualCompanions,
                          isLast: true,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  _PreferenceCard(
                    icon: Icons.account_balance_wallet_rounded,
                    title: 'Budget',
                    child: _ValueText(value: preferences.budget),
                  ),
                  const SizedBox(height: 14),
                  _PreferenceCard(
                    icon: Icons.near_me_rounded,
                    title: 'Distance',
                    child: _ValueText(value: preferences.distance),
                  ),
                  const SizedBox(height: 14),
                  _PreferenceCard(
                    icon: Icons.calendar_month_rounded,
                    title: 'Season',
                    child: _ValueText(value: preferences.season),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PreferenceCard extends StatelessWidget {
  const _PreferenceCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: Theme.of(context).colorScheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  height: 40,
                  width: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4EDF8),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: Theme.of(context).colorScheme.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _InterestsContent extends StatelessWidget {
  const _InterestsContent({required this.interests});

  final List<String> interests;

  @override
  Widget build(BuildContext context) {
    if (interests.isEmpty) {
      return const _NotSetText();
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final interest in interests) AppInfoChip(label: interest),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final hasValue = value.trim().isNotEmpty;
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              hasValue ? value : 'Not set',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: hasValue
                    ? Theme.of(context).colorScheme.onSurface
                    : Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 15,
                fontWeight: hasValue ? FontWeight.w700 : FontWeight.w500,
                fontStyle: hasValue ? FontStyle.normal : FontStyle.italic,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ValueText extends StatelessWidget {
  const _ValueText({required this.value});

  final String? value;

  @override
  Widget build(BuildContext context) {
    final text = value?.trim();
    if (text == null || text.isEmpty) {
      return const _NotSetText();
    }
    return Text(
      text,
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurface,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _NotSetText extends StatelessWidget {
  const _NotSetText();

  @override
  Widget build(BuildContext context) {
    return Text(
      'Not set',
      style: TextStyle(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
        fontSize: 15,
        fontStyle: FontStyle.italic,
      ),
    );
  }
}
