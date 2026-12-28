import 'package:flutter_test/flutter_test.dart';
import 'package:myyatra/data/data_use_inputs.dart';
import 'package:myyatra/models/journey_models.dart';
import 'package:myyatra/models/journal_entry_model.dart';
import 'package:myyatra/models/photo_model.dart';
import 'package:myyatra/models/place_model.dart';
import 'package:myyatra/models/visit_model.dart';
import 'package:myyatra/services/gap_summary_service.dart';
import 'package:myyatra/services/insights_service.dart';

void main() {
  GapAnalysisModel gaps({
    int visits = 5,
    Map<String, int>? counts = const {
      'Nature': 4,
      'Adventure': 0,
      'Culture': 3,
      'Food': 1,
      'Historical': 0,
      'Religious/Spiritual': 0,
    },
    int threshold = 2,
  }) => GapAnalysisModel(
    visitedDistricts: 0,
    targetDistricts: 0,
    unvisitedDistricts: const [],
    missingExperienceTypes: const [],
    coveragePercent: 0,
    experienceVisitCounts: counts,
    recordedVisits: visits,
    lowVisitThreshold: threshold,
  );

  test(
    'template names the mostly and rarely explored categories from counts',
    () {
      final summary = GapSummaryService.templateFor(gaps());
      expect(summary, contains('Nature (4 visits)'));
      expect(summary, contains('Adventure (0 visits)'));
      expect(summary, contains('Food (1 visit)'));
      expect(summary, isNot(contains('Culture (3 visits)')));
      expect(summary, contains('less often'));
    },
  );

  test(
    'AI response is used only when category groups match supplied data',
    () async {
      String? sentPrompt;
      final service = GapSummaryService(
        generate: (prompt) async {
          sentPrompt = prompt;
          return '{"mostlyExplored":["Nature"],"rarelyExplored":'
              '["Adventure","Food","Historical","Religious/Spiritual"]}';
        },
      );
      final result = await service.explain(gaps());
      expect(result.usedAi, isTrue);
      expect(result.text, contains('Nature (4 visits)'));
      expect(result.text, contains('Food (1 visit)'));
      expect(result.text, isNot(contains('love')));
      expect(sentPrompt, contains('"Nature":4'));
      expect(sentPrompt, isNot(contains('visit-private-id')));
    },
  );

  test(
    'invalid or unsupported AI categories use the grounded template',
    () async {
      final input = gaps();
      final result = await GapSummaryService(
        generate: (_) async =>
            '{"mostlyExplored":["Nature","Trekking"],"rarelyExplored":[]}',
      ).explain(input);
      expect(result.usedAi, isFalse);
      expect(result.text, GapSummaryService.templateFor(input));
      expect(result.text, isNot(contains('Trekking')));
    },
  );

  test('AI failure and timeout use the template without user retry', () async {
    final input = gaps();
    final offline = await GapSummaryService(
      generate: (_) async => throw StateError('offline'),
    ).explain(input);
    expect(offline.usedAi, isFalse);
    expect(offline.text, GapSummaryService.templateFor(input));

    final delayed = await GapSummaryService(
      timeout: const Duration(milliseconds: 1),
      generate: (_) async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        return '{}';
      },
    ).explain(input);
    expect(delayed.usedAi, isFalse);
    expect(delayed.text, GapSummaryService.templateFor(input));
  });

  test(
    'empty history and missing category data have clear summaries',
    () async {
      final empty = gaps(
        visits: 0,
        counts: {for (final category in journeyExperienceTypes) category: 0},
      );
      var aiCalled = false;
      final noVisits = await GapSummaryService(
        generate: (_) async {
          aiCalled = true;
          return '{}';
        },
      ).explain(empty);
      expect(noVisits.text, contains('not recorded any visits'));
      expect(noVisits.usedAi, isFalse);
      expect(aiCalled, isFalse);

      final unavailable = gaps(counts: null);
      expect(
        GapSummaryService.templateFor(unavailable),
        contains('counts are not available'),
      );
    },
  );

  test('each calculation uses only the visits passed for that user', () {
    TravelInsights compute(List<VisitModel> visits) =>
        TravelInsightsService.compute(
          visits: visits,
          journal: const <JournalEntryModel>[],
          photos: const <PhotoModel>[],
          districts: const [],
          places: const <PlaceModel>[],
        );
    final firstUser = compute([
      VisitModel(
        id: 'first-owner-visit',
        districtId: 'kaski',
        activityTypes: ['Nature'],
      ),
    ]);
    final secondUser = compute([
      VisitModel(
        id: 'second-owner-visit',
        districtId: 'kaski',
        activityTypes: ['Food'],
      ),
      VisitModel(
        id: 'second-owner-visit-2',
        districtId: 'kaski',
        activityTypes: ['Food'],
      ),
    ]);

    expect(firstUser.gapAnalysis.experienceVisitCounts!['Nature'], 1);
    expect(firstUser.gapAnalysis.experienceVisitCounts!['Food'], 0);
    expect(secondUser.gapAnalysis.experienceVisitCounts!['Nature'], 0);
    expect(secondUser.gapAnalysis.experienceVisitCounts!['Food'], 2);
  });
}
