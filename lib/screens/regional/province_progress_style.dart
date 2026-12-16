import 'package:flutter/material.dart';

import '../../models/province_progress_model.dart';

/// Consistent colours for the three province progress levels.
class ProvinceProgressStyle {
  const ProvinceProgressStyle({
    required this.fill,
    required this.border,
    required this.accent,
    required this.label,
    required this.description,
  });

  final Color fill;
  final Color border;
  final Color accent;
  final String label;
  final String description;

  static const notStarted = ProvinceProgressStyle(
    fill: Color(0xFFFCE4E2),
    border: Color(0xFFF1B8B3),
    accent: Color(0xFFC0392B),
    label: 'Not started',
    description: 'No districts visited (0%)',
  );

  static const inProgress = ProvinceProgressStyle(
    fill: Color(0xFFFFF1CC),
    border: Color(0xFFF0D58A),
    accent: Color(0xFFB7791F),
    label: 'In progress',
    description: 'Low progress (1–49%)',
  );

  static const wellExplored = ProvinceProgressStyle(
    fill: Color(0xFFE3F4E4),
    border: Color(0xFFA8D5A9),
    accent: Color(0xFF2E7D32),
    label: 'Well explored',
    description: 'Higher progress (50%+)',
  );

  static ProvinceProgressStyle of(ProvinceProgressLevel level) {
    switch (level) {
      case ProvinceProgressLevel.notStarted:
        return notStarted;
      case ProvinceProgressLevel.inProgress:
        return inProgress;
      case ProvinceProgressLevel.wellExplored:
        return wellExplored;
    }
  }

  static const all = [notStarted, inProgress, wellExplored];
}

class ProvinceLegendSwatch extends StatelessWidget {
  const ProvinceLegendSwatch({super.key, required this.style});

  final ProvinceProgressStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: style.fill,
            border: Border.all(color: style.border),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          style.label,
          style: const TextStyle(fontSize: 12, color: Color(0xFF6F6468)),
        ),
      ],
    );
  }
}

class ProvinceProgressBar extends StatelessWidget {
  const ProvinceProgressBar({
    super.key,
    required this.progress,
    this.height = 8,
  });

  final ProvinceProgress progress;
  final double height;

  @override
  Widget build(BuildContext context) {
    final style = ProvinceProgressStyle.of(progress.level);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LinearProgressIndicator(
        value: progress.fraction,
        minHeight: height,
        backgroundColor: Colors.white.withValues(alpha: 0.75),
        color: style.accent,
        semanticsLabel: '${progress.province} progress',
        semanticsValue: '${progress.percentage}%',
      ),
    );
  }
}
