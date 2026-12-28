import 'dart:async';
import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';

import '../data/data_use_inputs.dart';
import '../models/journey_models.dart';

typedef GapSummaryGenerator = Future<String> Function(String prompt);

class GapSummary {
  const GapSummary({required this.text, required this.usedAi});

  final String text;
  final bool usedAi;
}

/// Explains only the category counts already calculated from the owner's
/// Firestore visits. The model returns category lists, never free-form claims;
/// the displayed wording is built locally from those verified lists.
class GapSummaryService {
  const GapSummaryService({
    this.generate,
    this.timeout = const Duration(seconds: 8),
  });

  final GapSummaryGenerator? generate;
  final Duration timeout;

  Future<GapSummary> explain(GapAnalysisModel gaps) async {
    final fallback = templateFor(gaps);
    final counts = gaps.experienceVisitCounts;
    if (gaps.recordedVisits == 0 ||
        counts == null ||
        !_hasCategoryData(counts)) {
      return GapSummary(text: fallback, usedAi: false);
    }

    try {
      final prompt = _prompt(gaps, counts);
      final raw = await (generate ?? _generateWithFirebase)(prompt)
          .timeout(timeout);
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return GapSummary(text: fallback, usedAi: false);
      }
      final mostly = _stringSet(decoded['mostlyExplored']);
      final rarely = _stringSet(decoded['rarelyExplored']);
      final expectedMostly = _mostlyExplored(counts);
      final expectedRarely = _rarelyExplored(counts, gaps.lowVisitThreshold);
      if (mostly == null ||
          rarely == null ||
          !_sameSet(mostly, expectedMostly) ||
          !_sameSet(rarely, expectedRarely)) {
        return GapSummary(text: fallback, usedAi: false);
      }
      return GapSummary(text: _render(mostly, rarely, counts), usedAi: true);
    } on Object {
      return GapSummary(text: fallback, usedAi: false);
    }
  }

  static String templateFor(GapAnalysisModel gaps) {
    if (gaps.recordedVisits == 0) {
      return 'You have not recorded any visits yet, so there is not enough travel data to explain your experience gaps.';
    }
    final counts = gaps.experienceVisitCounts;
    if (counts == null) {
      return 'Your experience category counts are not available yet, so your travel gaps cannot be explained right now.';
    }
    if (!_hasCategoryData(counts)) {
      return 'Your visits are recorded, but none has an available experience category yet. Add categories to your visits to see what you have explored most and least.';
    }
    return _render(
      _mostlyExplored(counts),
      _rarelyExplored(counts, gaps.lowVisitThreshold),
      counts,
    );
  }

  static bool _hasCategoryData(Map<String, int> counts) =>
      journeyExperienceTypes.any((category) => (counts[category] ?? 0) > 0);

  static Set<String> _mostlyExplored(Map<String, int> counts) {
    final maximum = journeyExperienceTypes.fold<int>(
      0,
      (value, category) =>
          (counts[category] ?? 0) > value ? counts[category]! : value,
    );
    return {
      if (maximum > 0)
        for (final category in journeyExperienceTypes)
          if ((counts[category] ?? 0) == maximum) category,
    };
  }

  static Set<String> _rarelyExplored(Map<String, int> counts, int threshold) =>
      {
        for (final category in journeyExperienceTypes)
          if ((counts[category] ?? 0) <= threshold) category,
      };

  static String _render(
    Set<String> mostly,
    Set<String> rarely,
    Map<String, int> counts,
  ) {
    final mostText = mostly.isEmpty
        ? 'no category stands out yet'
        : _categoryList(mostly, counts);
    final rareText = rarely.isEmpty
        ? 'none of the categories have low visit counts'
        : _categoryList(rarely, counts);
    return 'You have explored $mostText the most. You have explored $rareText less often.';
  }

  static String _categoryList(Set<String> categories, Map<String, int> counts) {
    final ordered = [
      for (final category in journeyExperienceTypes)
        if (categories.contains(category))
          '$category (${counts[category] ?? 0} ${(counts[category] ?? 0) == 1 ? 'visit' : 'visits'})',
    ];
    if (ordered.length < 2) return ordered.join();
    if (ordered.length == 2) return '${ordered[0]} and ${ordered[1]}';
    return '${ordered.take(ordered.length - 1).join(', ')}, and ${ordered.last}';
  }

  static bool _sameSet(Set<String> actual, Set<String> expected) =>
      actual.length == expected.length && actual.containsAll(expected);

  static Set<String>? _stringSet(Object? value) {
    if (value is! List || value.any((item) => item is! String)) return null;
    return value.cast<String>().toSet();
  }

  static String _prompt(GapAnalysisModel gaps, Map<String, int> counts) {
    final orderedCounts = {
      for (final category in journeyExperienceTypes)
        category: counts[category] ?? 0,
    };
    return 'Using only this JSON data, return JSON with string arrays named '
        '"mostlyExplored" and "rarelyExplored". mostlyExplored must contain '
        'only every category tied for the highest count above zero. '
        'rarelyExplored must contain only categories with counts at or below '
        'the threshold. Do not add categories or other keys. Data: '
        '${jsonEncode({'counts': orderedCounts, 'threshold': gaps.lowVisitThreshold})}';
  }

  static Future<String> _generateWithFirebase(String prompt) async {
    final model = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-2.5-flash',
      generationConfig: GenerationConfig(responseMimeType: 'application/json'),
    );
    final response = await model.generateContent([Content.text(prompt)]);
    return response.text ?? '';
  }
}
