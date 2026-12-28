import 'package:flutter/material.dart';

import '../../services/travel_habits_service.dart';
import '../../services/travel_interest_service.dart';
import '../../theme/appearance.dart';
import '../auth/auth_widgets.dart';
import 'data_use_screen.dart';
import 'preferences_screen.dart';
import 'travel_interest_selection_screen.dart';
import 'travel_habits_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    this.email,
    this.travelHabits,
    this.travelInterests,
  });

  final String? email;
  final TravelHabitsService? travelHabits;
  final TravelInterestService? travelInterests;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        title: const Text('Settings'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const AppearancePicker(),
            const SizedBox(height: 12),
            if (email != null && email!.isNotEmpty) ...[
              Card(
                color: Theme.of(context).colorScheme.surface,
                child: ListTile(
                  leading: const Icon(
                    Icons.account_circle_outlined,
                    color: AuthPalette.purple,
                  ),
                  title: const Text('Signed in'),
                  subtitle: Text(email!),
                ),
              ),
              const SizedBox(height: 12),
            ],
            Card(
              color: Theme.of(context).colorScheme.surface,
              child: ListTile(
                leading: Icon(
                  Icons.tune_rounded,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Preferences'),
                subtitle: const Text(
                  'View and edit your interests, habits, budget, distance, '
                  'and season.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PreferencesScreen(
                      service: travelHabits,
                      onEdit: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              TravelHabitsScreen(service: travelHabits),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.surface,
              child: ListTile(
                leading: Icon(
                  Icons.explore_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Travel interests'),
                subtitle: const Text(
                  'Choose the travel experiences that inspire you.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final saved = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => TravelInterestSelectionScreen(
                        service: travelInterests,
                      ),
                    ),
                  );
                  if (saved == true && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Travel interests saved.')),
                    );
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.surface,
              child: ListTile(
                leading: const Icon(
                  Icons.luggage_outlined,
                  color: AuthPalette.purple,
                ),
                title: const Text('Travel habits'),
                subtitle: const Text(
                  'Set your travel frequency, style, and usual companions.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => TravelHabitsScreen(service: travelHabits),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.surface,
              child: ListTile(
                leading: Icon(
                  Icons.privacy_tip_outlined,
                  color: Theme.of(context).colorScheme.primary,
                ),
                title: const Text('Data use'),
                subtitle: const Text(
                  'See the inputs used for Journey DNA, gap analysis, and '
                  'recommendations.',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DataUseScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              color: Theme.of(context).colorScheme.surface,
              child: ListTile(
                leading: Icon(Icons.lock_outline, color: AuthPalette.purple),
                title: Text('Privacy'),
                subtitle: Text(
                  'Your visits, journal entries, and photos are visible only to '
                  'you. Public reviews show your display name only.',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
