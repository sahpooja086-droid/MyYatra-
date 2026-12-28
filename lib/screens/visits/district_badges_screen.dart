import 'package:flutter/material.dart';

import '../../services/district_rewards_service.dart';

class DistrictBadgesScreen extends StatelessWidget {
  const DistrictBadgesScreen({super.key, required this.service});
  final DistrictRewardsService service;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('My badges')),
    body: StreamBuilder<List<DistrictBadge>>(
      stream: DistrictRewardFeatures.badgeCollection ? service.watchBadges() : const Stream.empty(),
      builder: (context, snapshot) {
        if (!DistrictRewardFeatures.badgeCollection) {
          return const Center(child: Text('Badges are currently unavailable.'));
        }
        if (snapshot.hasError) return Center(child: Text('Could not load badges: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final badges = snapshot.data!;
        if (badges.isEmpty) {
          return const Center(child: Text('Your earned badges will appear here.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: badges.length,
          itemBuilder: (context, index) {
            final badge = badges[index];
            return Card(
              child: ListTile(
                leading: const CircleAvatar(child: Icon(Icons.workspace_premium)),
                title: Text(badge.title),
                subtitle: Text(badge.description),
              ),
            );
          },
        );
      },
    ),
  );
}
