import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

const String lessExploredLabelText = 'Less-explored';
const String lessExploredInfoNote =
    'The less-explored label comes from data kept by the MyYatra team.';

Future<void> showLessExploredInfo(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Less-explored label'),
      content: const Text(lessExploredInfoNote),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// Editorial label shown only for districts explicitly tagged by the team.
class LessExploredLabel extends StatelessWidget {
  const LessExploredLabel({super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 2,
      runSpacing: 2,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: AppColors.sand,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0x338E2442)),
          ),
          child: Text(
            lessExploredLabelText,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        SizedBox(
          width: 28,
          height: 28,
          child: IconButton(
            tooltip: 'About less-explored label',
            padding: EdgeInsets.zero,
            iconSize: 16,
            color: Theme.of(context).colorScheme.primary,
            onPressed: () => showLessExploredInfo(context),
            icon: const Icon(Icons.info_outline),
          ),
        ),
      ],
    );
  }
}
