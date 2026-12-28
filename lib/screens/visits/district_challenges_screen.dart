import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/district_visit_model.dart';
import '../../services/district_rewards_service.dart';
import '../../services/district_visits_service.dart';

class DistrictChallenge {
  const DistrictChallenge({required this.id, required this.title, required this.description,
    required this.province, required this.target});
  final String id;
  final String title;
  final String description;
  final String province;
  final int target;

  int progress(Iterable<DistrictVisitModel> visits) => visits
      .map((visit) => NepalDistrictDirectory.byId(visit.districtId))
      .where((district) => district?.province == province).length;

  static const all = [
    DistrictChallenge(id: 'bagmati-explorer', title: 'Bagmati Explorer',
      description: 'Visit 3 districts in Bagmati Province.', province: 'Bagmati', target: 3),
    DistrictChallenge(id: 'gandaki-trail', title: 'Gandaki Trail',
      description: 'Visit 3 districts in Gandaki Province.', province: 'Gandaki', target: 3),
    DistrictChallenge(id: 'koshi-discovery', title: 'Koshi Discovery',
      description: 'Visit 3 districts in Koshi Province.', province: 'Koshi', target: 3),
    DistrictChallenge(id: 'province-hopper', title: 'Province Hopper',
      description: 'Visit districts in 3 different provinces.', province: '', target: 3),
  ];
}

class DistrictChallengesScreen extends StatelessWidget {
  const DistrictChallengesScreen({super.key, required this.visitsService});
  final DistrictVisitsService visitsService;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('District challenges')),
    body: StreamBuilder<Map<String, DistrictVisitModel>>(
      stream: DistrictRewardFeatures.challengeProgress ? visitsService.watchVisits() : const Stream.empty(),
      builder: (context, snapshot) {
        if (!DistrictRewardFeatures.challengeProgress) {
          return const Center(child: Text('Challenges are currently unavailable.'));
        }
        if (snapshot.hasError) return Center(child: Text('Could not load challenges: ${snapshot.error}'));
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final visits = snapshot.data!.values;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (final challenge in DistrictChallenge.all)
              _ChallengeCard(challenge: challenge, visits: visits),
          ],
        );
      },
    ),
  );
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({required this.challenge, required this.visits});
  final DistrictChallenge challenge;
  final Iterable<DistrictVisitModel> visits;

  @override
  Widget build(BuildContext context) {
    final count = challenge.id == 'province-hopper'
        ? visits.map((visit) => NepalDistrictDirectory.byId(visit.districtId)?.province)
            .whereType<String>().toSet().length
        : challenge.progress(visits);
    final progress = (count / challenge.target).clamp(0.0, 1.0).toDouble();
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(challenge.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(challenge.description),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 6),
          Text(count >= challenge.target
              ? '$count / ${challenge.target} - Completed'
              : '$count / ${challenge.target} districts'),
        ]),
      ),
    );
  }
}
