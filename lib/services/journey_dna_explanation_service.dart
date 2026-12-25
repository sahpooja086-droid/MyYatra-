import 'dart:async';
import 'dart:convert';

import 'package:firebase_ai/firebase_ai.dart';

import '../data/nepal_district_directory.dart';
import '../models/journey_dna.dart';

typedef JourneyDnaExplanationGenerator = Future<String> Function(String prompt);

class JourneyDnaExplanation {
  const JourneyDnaExplanation({required this.text, required this.usedAi});

  final String text;
  final bool usedAi;
}

/// Explains a Journey DNA result using only the owner's verified interests,
/// preferences, and visits. When the AI service is unreachable, the fixed
/// template built from the same inputs is returned instead.
class JourneyDnaExplanationService {
  const JourneyDnaExplanationService({
    this.generate,
    this.timeout = const Duration(seconds: 8),
  });

  final JourneyDnaExplanationGenerator? generate;
  final Duration timeout;

  Future<JourneyDnaExplanation> explain({
    required JourneyDna dna,
    JourneyDnaPreferences preferences = const JourneyDnaPreferences(),
    Iterable<String> visitedDistricts = const [],
    Iterable<String> visitHighlights = const [],
  }) async {
    final fallback = templateFor(
      dna: dna,
      preferences: preferences,
      visitedDistricts: visitedDistricts,
      visitHighlights: visitHighlights,
    );
    if (dna.travelerType == null) {
      return JourneyDnaExplanation(text: fallback, usedAi: false);
    }
    try {
      final prompt = _prompt(
        dna,
        preferences,
        visitedDistricts,
        visitHighlights,
      );
      final raw = await (generate ?? _generateWithFirebase)(prompt)
          .timeout(timeout);
      final text = _responseText(raw);
      if (text == null) {
        return JourneyDnaExplanation(text: fallback, usedAi: false);
      }
      return JourneyDnaExplanation(text: text, usedAi: true);
    } on Object {
      return JourneyDnaExplanation(text: fallback, usedAi: false);
    }
  }

  static String templateFor({
    required JourneyDna dna,
    JourneyDnaPreferences preferences = const JourneyDnaPreferences(),
    Iterable<String> visitedDistricts = const [],
    Iterable<String> visitHighlights = const [],
  }) {
    final travelerType = dna.travelerType;
    if (travelerType == null) {
      return 'Your Journey DNA does not have enough travel or preference data yet. '
          'Add your travel interests or record a visit to a district or place to start shaping your traveler type.';
    }
    final interests = _knownCategories(preferences.interests);
    final habits = _knownCategories(preferences.habitCategories);
    final districts = _cleanLabels(visitedDistricts);
    final highlights = _cleanLabels(visitHighlights);
    final leader = dna.leadingCategory;

    final sentences = <String>[];
    switch (dna.basis) {
      case JourneyDnaBasis.travelHistory:
        if (interests.isNotEmpty) {
          sentences.add(
            'Your interest in ${_join(interests)} helps shape your Journey DNA as $travelerType.',
          );
        } else {
          sentences.add(
            'Your recorded travel history shapes your Journey DNA as $travelerType.',
          );
        }
        if (districts.isNotEmpty) {
          sentences.add(
            'You have recorded visits in ${_join(districts)}'
            '${highlights.isNotEmpty ? ', including ${_join(highlights)}' : ''}.',
          );
        } else if (highlights.isNotEmpty) {
          sentences.add('Your recorded visits include ${_join(highlights)}.');
        } else {
          sentences.add('Your recorded visits do not name any districts yet.');
        }
        sentences.add(
          leader == null
              ? 'Your categories are closely balanced, which is why your result is $travelerType.'
              : '$leader is your strongest category, so it leads your result.',
        );
      case JourneyDnaBasis.preferencesOnly:
        if (interests.isNotEmpty && habits.isNotEmpty) {
          sentences.add(
            'Your interests in ${_join(interests)} and your travel habits in ${_join(habits)} shape your Journey DNA as $travelerType.',
          );
        } else if (interests.isNotEmpty) {
          sentences.add(
            'Your interests in ${_join(interests)} shape your Journey DNA as $travelerType.',
          );
        } else {
          sentences.add(
            'Your travel habits in ${_join(habits)} shape your Journey DNA as $travelerType.',
          );
        }
        sentences.add(
          'You do not have recorded visits yet, so this explanation uses your preferences only.',
        );
        if (leader != null) {
          sentences.add(
            '$leader is your strongest category, so it leads your result.',
          );
        }
      case JourneyDnaBasis.insufficientData:
        sentences.add(
          'Your Journey DNA does not have enough travel or preference data yet.',
        );
        sentences.add(
          'Add your travel interests or record a visit to a district or place to start shaping your traveler type.',
        );
    }
    return sentences.join(' ');
  }

  static List<String> _orderedCategories(Iterable<String> values) {
    final selected = values.toSet();
    return [
      for (final category in NepalDistrictDirectory.experienceCategories)
        if (selected.contains(category)) category,
    ];
  }

  static List<String> _knownCategories(Iterable<String> values) =>
      _orderedCategories(values);

  static List<String> _cleanLabels(Iterable<String> values) {
    final seen = <String>{};
    final labels = <String>[];
    for (final value in values) {
      final trimmed = value.trim();
      if (trimmed.isEmpty || !seen.add(trimmed.toLowerCase())) continue;
      labels.add(trimmed);
    }
    return labels;
  }

  static String _join(List<String> items) {
    if (items.isEmpty) return '';
    if (items.length == 1) return items.first;
    if (items.length == 2) return '${items[0]} and ${items[1]}';
    return '${items.take(items.length - 1).join(', ')}, and ${items.last}';
  }

  static String? _responseText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          for (final key in const ['explanation', 'text', 'summary']) {
            final value = decoded[key];
            if (value is String && value.trim().isNotEmpty) {
              return value.trim();
            }
          }
          return null;
        }
      } on FormatException {
        return null;
      }
    }
    return trimmed;
  }

  static String _prompt(
    JourneyDna dna,
    JourneyDnaPreferences preferences,
    Iterable<String> visitedDistricts,
    Iterable<String> visitHighlights,
  ) {
    final data = {
      'travelerType': dna.travelerType,
      'basis': dna.basis.name,
      'leadingCategory': dna.leadingCategory,
      'scores': dna.scores,
      'interests': _knownCategories(preferences.interests),
      'habitCategories': _knownCategories(preferences.habitCategories),
      'visitedDistricts': _cleanLabels(visitedDistricts),
      'visitHighlights': _cleanLabels(visitHighlights),
    };
    return 'Explain this traveler\'s Journey DNA in 2 to 4 short sentences '
        'using only the data in this JSON. Mention their own interests and '
        'recorded visits when present. Do not invent places, scores, counts, '
        'or preferences, and return plain text only. Data: ${jsonEncode(data)}';
  }

  static Future<String> _generateWithFirebase(String prompt) async {
    final model = FirebaseAI.googleAI().generativeModel(
      model: 'gemini-2.5-flash',
    );
    final response = await model.generateContent([Content.text(prompt)]);
    return response.text ?? '';
  }
}
