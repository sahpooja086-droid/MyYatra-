import 'package:flutter/material.dart';

import '../../widgets/myyatra_logo.dart';
import '../auth/auth_widgets.dart';

/// The simplest possible home screen for a signed-in user.
class DashboardScreen extends StatelessWidget {
  const DashboardScreen({
    super.key,
    required this.onSignOut,
    this.email,
    this.onRefreshAuthorization,
    this.visitedDistrictCompletion,
    this.onVisitedDistrictSetup,
    this.onExploreDistricts,
    this.onPlanTrip,
    this.onOpenRecommendations,
  });

  final VoidCallback onSignOut;
  final VoidCallback? onRefreshAuthorization;
  final Stream<bool>? visitedDistrictCompletion;
  final VoidCallback? onVisitedDistrictSetup;
  final VoidCallback? onExploreDistricts;
  final VoidCallback? onPlanTrip;
  final VoidCallback? onOpenRecommendations;

  /// Shown as "Signed in as ..." when it is known.
  final String? email;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthPalette.cream,
      appBar: AppBar(
        backgroundColor: AuthPalette.maroon,
        foregroundColor: Colors.white,
        title: const Text('Dashboard'),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(
                    child: MyYatraLogo(size: MyYatraLogoSize.medium),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Welcome to MyYatra',
                    textAlign: TextAlign.center,
                    style: authHeadingStyle(fontSize: 28),
                  ),
                  const SizedBox(height: 10),
                  if (email != null) ...[
                    Text(
                      'Signed in as $email',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AuthPalette.mutedText,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(height: 6),
                  ],
                  const Text(
                    'Your travel dashboard is coming soon.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AuthPalette.mutedText,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 32),
                  if (visitedDistrictCompletion != null)
                    StreamBuilder<bool>(
                      stream: visitedDistrictCompletion,
                      builder: (context, completion) {
                        if (completion.hasError) {
                          return const Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: Text(
                              'Could not check district setup. Refresh authorization to retry.',
                              textAlign: TextAlign.center,
                            ),
                          );
                        }
                        if (completion.data != false) {
                          return const SizedBox.shrink();
                        }
                        return TextButton(
                          onPressed: onVisitedDistrictSetup,
                          child: const Text('Set up visited districts'),
                        );
                      },
                    ),
                  if (onExploreDistricts != null)
                    TextButton(
                      onPressed: onExploreDistricts,
                      child: const Text('Explore district map'),
                    ),
                  if (onOpenRecommendations != null)
                    TextButton(
                      onPressed: onOpenRecommendations,
                      child: const Text('Recommendations'),
                    ),
                  if (onPlanTrip != null) ...[
                    const SizedBox(height: 12),
                    AuthPrimaryButton(
                      label: 'Plan my trip',
                      trailingIcon: Icons.tune,
                      onPressed: onPlanTrip!,
                    ),
                  ],
                  const SizedBox(height: 12),
                  AuthPrimaryButton(
                    label: 'Sign out',
                    trailingIcon: Icons.logout,
                    onPressed: onSignOut,
                  ),
                  if (onRefreshAuthorization != null)
                    TextButton(
                      onPressed: onRefreshAuthorization,
                      child: const Text('Refresh authorization'),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
