import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../models/district_challenge_model.dart';
import '../../models/district_model.dart';
import '../../models/district_visit_model.dart';
import '../../services/district_challenge_service.dart';
import '../../services/district_rewards_service.dart';
import '../../services/district_visits_service.dart';
import '../../services/insights_service.dart';

export '../../models/district_challenge_model.dart';

typedef GeneratedChallengeLoader = Future<List<DistrictChallenge>> Function();

class DistrictChallengesScreen extends StatefulWidget {
  const DistrictChallengesScreen({
    super.key,
    required this.visitsService,
    this.loadGeneratedChallenges,
  });

  final DistrictVisitsService visitsService;

  /// Test hook that replaces the Firestore-backed gap challenge generation.
  final GeneratedChallengeLoader? loadGeneratedChallenges;

  @override
  State<DistrictChallengesScreen> createState() =>
      _DistrictChallengesScreenState();
}

enum ChallengeResponse { accepted, dismissed }

class _DistrictChallengesScreenState extends State<DistrictChallengesScreen> {
  List<DistrictChallenge> _generated = const [];
  final Map<String, ChallengeResponse> _responses = {};

  @override
  void initState() {
    super.initState();
    _loadGeneratedChallenges();
  }

  void _respond(DistrictChallenge challenge, ChallengeResponse response) {
    setState(() => _responses[challenge.id] = response);
  }

  Future<void> _loadGeneratedChallenges() async {
    try {
      final loader =
          widget.loadGeneratedChallenges ?? _defaultLoadGeneratedChallenges;
      final challenges = await loader();
      if (!mounted) return;
      setState(() => _generated = challenges);
    } catch (_) {
      if (!mounted) return;
      setState(() => _generated = const []);
    }
  }

  static Future<List<DistrictChallenge>> _defaultLoadGeneratedChallenges() async {
    final auth = FirebaseAuth.instance;
    final firestore = FirebaseFirestore.instance;
    final uid = auth.currentUser?.uid;
    if (uid == null || uid.isEmpty) return const [];
    final insights = await TravelInsightsService(
      auth: auth,
      firestore: firestore,
    ).loadSaved();
    if (insights == null) return const [];
    final districtsSnapshot = await firestore.collection('districts').get();
    final districts = districtsSnapshot.docs
        .map(DistrictModel.fromFirestore)
        .toList(growable: false);
    final visitsSnapshot = await firestore
        .collection('users')
        .doc(uid)
        .collection('districtVisits')
        .get();
    final visitedIds = visitsSnapshot.docs
        .map((doc) => doc.data()['districtId'])
        .whereType<String>();
    return DistrictChallengeGenerator.generate(
      gaps: insights.gapAnalysis,
      districts: districts,
      visitedDistrictIds: visitedIds,
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('District challenges')),
    body: StreamBuilder<Map<String, DistrictVisitModel>>(
      stream: DistrictRewardFeatures.challengeProgress
          ? widget.visitsService.watchVisits()
          : const Stream.empty(),
      builder: (context, snapshot) {
        if (!DistrictRewardFeatures.challengeProgress) {
          return const Center(
            child: Text('Challenges are currently unavailable.'),
          );
        }
        if (snapshot.hasError) {
          return Center(
            child: Text('Could not load challenges: ${snapshot.error}'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final visits = snapshot.data!.values;
        final generated = _generated
            .where(
              (challenge) =>
                  _responses[challenge.id] != ChallengeResponse.dismissed,
            )
            .toList(growable: false);
        final challenges = [
          ...generated,
          ...DistrictChallenge.all.where(
            (challenge) =>
                _responses[challenge.id] != ChallengeResponse.dismissed,
          ),
        ];
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (generated.isNotEmpty) ...[
              Text(
                'Challenges for your gaps',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
            ],
            for (final challenge in challenges)
              _ChallengeCard(
                key: ValueKey('challenge-${challenge.id}'),
                challenge: challenge,
                visits: visits,
                response: _responses[challenge.id],
                onAccept: () =>
                    _respond(challenge, ChallengeResponse.accepted),
                onDismiss: () =>
                    _respond(challenge, ChallengeResponse.dismissed),
              ),
          ],
        );
      },
    ),
  );
}

class _ChallengeCard extends StatelessWidget {
  const _ChallengeCard({
    super.key,
    required this.challenge,
    required this.visits,
    required this.response,
    required this.onAccept,
    required this.onDismiss,
  });
  final DistrictChallenge challenge;
  final Iterable<DistrictVisitModel> visits;
  final ChallengeResponse? response;
  final VoidCallback onAccept;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final count = challenge.progress(visits);
    final progress = (count / challenge.target).clamp(0.0, 1.0).toDouble();
    final completed =
        response == ChallengeResponse.accepted && count >= challenge.target;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(
                challenge.title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (completed)
              const Chip(
                avatar: Icon(Icons.verified_outlined, size: 18),
                label: Text('Completed'),
              )
            else if (response == ChallengeResponse.accepted)
              const Chip(
                avatar: Icon(Icons.check_circle_outline, size: 18),
                label: Text('Accepted'),
              ),
          ]),
          const SizedBox(height: 4),
          Text(challenge.description),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: progress),
          const SizedBox(height: 6),
          Text(count >= challenge.target
              ? '$count / ${challenge.target} - Completed'
              : '$count / ${challenge.target} districts'),
          if (response == null) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  key: ValueKey('dismiss-challenge-${challenge.id}'),
                  onPressed: onDismiss,
                  child: const Text('Dismiss'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: ValueKey('accept-challenge-${challenge.id}'),
                  onPressed: onAccept,
                  child: const Text('Accept'),
                ),
              ],
            ),
          ],
        ]),
      ),
    );
  }
}
