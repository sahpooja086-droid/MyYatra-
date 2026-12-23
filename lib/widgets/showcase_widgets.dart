import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/showcase_theme.dart';

class ShowcasePaper extends StatelessWidget {
  const ShowcasePaper({
    super.key,
    required this.child,
    this.gradient = ShowcaseColors.paperGradient,
  });

  final Widget child;
  final Gradient gradient;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: Theme.of(context).brightness == Brightness.dark
          ? LinearGradient(
              colors: [
                Theme.of(context).scaffoldBackgroundColor,
                Theme.of(context).colorScheme.surface,
              ],
            )
          : gradient,
    ),
    child: child,
  );
}

class ShowcaseCard extends StatelessWidget {
  const ShowcaseCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpace.gutter),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    color: Theme.of(context).colorScheme.surface,
    surfaceTintColor: Colors.transparent,
    elevation: 1,
    shadowColor: const Color(0x1540202A),
    shape: RoundedRectangleBorder(
      borderRadius: AppShape.card,
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

class ShowcaseButton extends StatelessWidget {
  const ShowcaseButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => FilledButton(
    style: FilledButton.styleFrom(
      backgroundColor: Theme.of(context).colorScheme.primary,
      foregroundColor: Theme.of(context).colorScheme.onPrimary,
      minimumSize: const Size(64, 48),
      shape: const RoundedRectangleBorder(borderRadius: AppShape.control),
    ),
    onPressed: onPressed,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon case final glyph?) ...[
          Icon(glyph, size: 18),
          const SizedBox(width: AppSpace.compact),
        ],
        Flexible(child: Text(label, textAlign: TextAlign.center)),
      ],
    ),
  );
}

class ShowcaseFilterChip extends StatelessWidget {
  const ShowcaseFilterChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.category,
    this.selectedColor,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool>? onSelected;
  final ShowcaseCategory? category;
  final Color? selectedColor;

  @override
  Widget build(BuildContext context) => FilterChip(
    label: Text(label),
    avatar: category == null
        ? null
        : ShowcaseCategoryIcon(
            category: category!,
            size: 20,
            foregroundColor: selected
                ? Theme.of(context).colorScheme.onPrimary
                : null,
          ),
    selected: selected,
    showCheckmark: false,
    selectedColor: selectedColor ?? Theme.of(context).colorScheme.primary,
    backgroundColor: Theme.of(context).colorScheme.surface,
    labelStyle: TextStyle(
      color: selected
          ? Theme.of(context).colorScheme.onPrimary
          : Theme.of(context).colorScheme.primary,
    ),
    side: BorderSide(
      color: selected
          ? selectedColor ?? Theme.of(context).colorScheme.primary
          : Theme.of(context).colorScheme.outlineVariant,
    ),
    shape: const RoundedRectangleBorder(borderRadius: AppShape.control),
    onSelected: onSelected,
  );
}

/// Keeps the catalog's category keys intact and supplies display labels.
enum ShowcaseCategory {
  nature('Nature', 'Nature', Icons.park_outlined, ShowcaseColors.oliveGreen),
  adventure(
    'Adventure',
    'Adventure',
    Icons.landscape_outlined,
    ShowcaseColors.lavender,
  ),
  culture(
    'Culture',
    'Culture',
    Icons.temple_buddhist_outlined,
    ShowcaseColors.goldenYellow,
  ),
  historical(
    'Historical',
    'Heritage',
    Icons.account_balance_outlined,
    ShowcaseColors.burgundy,
  ),
  food('Food', 'Food', Icons.restaurant_outlined, ShowcaseColors.goldenYellow),
  spiritual(
    'Religious/Spiritual',
    'Spiritual',
    Icons.spa_outlined,
    ShowcaseColors.pastelPink,
  );

  const ShowcaseCategory(this.catalogKey, this.label, this.icon, this.accent);

  final String catalogKey;
  final String label;
  final IconData icon;
  final Color accent;

  static ShowcaseCategory? fromCatalogKey(String key) {
    for (final category in values) {
      if (category.catalogKey == key) return category;
    }
    return null;
  }
}

class ShowcaseCategoryIcon extends StatelessWidget {
  const ShowcaseCategoryIcon({
    super.key,
    required this.category,
    this.size = 40,
    this.foregroundColor,
  });

  final ShowcaseCategory category;
  final double size;
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: category.accent.withValues(alpha: .21),
          shape: BoxShape.circle,
        ),
        child: Icon(
          category.icon,
          size: size * .55,
          color: foregroundColor ?? Theme.of(context).colorScheme.primary,
        ),
      ),
    ),
  );
}

class ShowcaseHimalayanArtwork extends StatelessWidget {
  const ShowcaseHimalayanArtwork({super.key, this.height = 108});

  static const asset = 'assets/showcase/himalayan-temple.png';
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    width: double.infinity,
    child: Image.asset(
      asset,
      fit: BoxFit.contain,
      alignment: Alignment.bottomCenter,
      excludeFromSemantics: true,
    ),
  );
}

/// Uses local illustration when a destination has no usable thumbnail.
class ShowcaseThumbnail extends StatelessWidget {
  const ShowcaseThumbnail({
    super.key,
    this.imageUrl,
    this.width = 68,
    this.height = 58,
  });

  final String? imageUrl;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Image.asset(
        ShowcaseHimalayanArtwork.asset,
        fit: BoxFit.cover,
        alignment: Alignment.bottomRight,
        excludeFromSemantics: true,
      ),
    );
    final uri = Uri.tryParse(imageUrl?.trim() ?? '');
    final hasImage =
        uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
    return ClipRRect(
      borderRadius: AppShape.control,
      child: SizedBox(
        width: width,
        height: height,
        child: hasImage
            ? Image.network(
                uri.toString(),
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                frameBuilder: (context, child, frame, synchronous) =>
                    synchronous || frame != null ? child : fallback,
                errorBuilder: (context, error, stack) => fallback,
              )
            : fallback,
      ),
    );
  }
}
