import 'package:flutter/material.dart';

import '../../widgets/myyatra_logo.dart';
import '../auth/auth_widgets.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({
    super.key,
    required this.onManageDistricts,
    required this.onManagePlaces,
    required this.onSignOut,
  });

  final VoidCallback onManageDistricts;
  final VoidCallback onManagePlaces;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthPalette.cream,
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        backgroundColor: AuthPalette.maroon,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Log out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: MyYatraLogo()),
                  const SizedBox(height: 32),
                  AuthPrimaryButton(
                    label: 'Manage Districts',
                    trailingIcon: Icons.map_outlined,
                    onPressed: onManageDistricts,
                  ),
                  const SizedBox(height: 12),
                  AuthPrimaryButton(
                    label: 'Manage Places',
                    trailingIcon: Icons.place_outlined,
                    onPressed: onManagePlaces,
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
