import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../widgets/less_explored_label.dart';
import '../../widgets/myyatra_logo.dart';

import '../../theme/app_theme.dart';

const _heroImage = 'assets/images/dashboard_himalaya.jpg';

class DashboardHero extends StatelessWidget {
  const DashboardHero({
    super.key,
    required this.name,
    required this.loadingName,
    required this.statistics,
    required this.onNotification,
    required this.onProfile,
  });

  final String name;
  final bool loadingName;
  final Widget statistics;
  final VoidCallback onNotification;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          bottom: 48,
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(
              bottom: Radius.elliptical(110, 26),
            ),
            child: ColoredBox(
              color: const Color(0xFF51637C),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.asset(
                    _heroImage,
                    fit: BoxFit.cover,
                    alignment: Alignment.centerRight,
                    excludeFromSemantics: true,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Color(0xAD162538),
                          Color(0x57162538),
                          Color(0x00162538),
                        ],
                        stops: [0, .51, .87],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const SizedBox(height: 70, width: double.infinity),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      borderRadius: AppShape.control,
                      boxShadow: AppShadows.subtle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      child: SizedBox(
                        width: 66,
                        child: MyYatraLogo(size: MyYatraLogoSize.medium),
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _HeroAction(
                      tooltip: 'Open navigation menu',
                      icon: Icons.menu_rounded,
                      onPressed: Scaffold.of(context).openDrawer,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _HeroAction(
                          tooltip: 'Notifications',
                          icon: Icons.notifications_none_rounded,
                          onPressed: onNotification,
                        ),
                        const SizedBox(width: 4),
                        _HeroAction(
                          tooltip: 'Open profile',
                          icon: Icons.person_outline_rounded,
                          onPressed: onProfile,
                          prominent: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 31),
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: MediaQuery.sizeOf(context).width < 350 ? .85 : .70,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Welcome Back!', style: AppType.heroHeading),
                    const SizedBox(height: 4),
                    if (loadingName)
                      Semantics(
                        label: 'Loading profile',
                        child: const SizedBox(
                          width: 64,
                          child: LinearProgressIndicator(color: Colors.white),
                        ),
                      )
                    else
                      Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.heroName,
                      ),
                    const SizedBox(height: 8),
                    const Text(
                      'Your AI-powered travel companion to explore, plan and discover Nepal.',
                      style: AppType.heroSubtitle,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: statistics,
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroAction extends StatelessWidget {
  const _HeroAction({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.prominent = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback onPressed;
  final bool prominent;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: AppShadows.subtle,
    ),
    child: IconButton(
      tooltip: tooltip,
      iconSize: 21,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        backgroundColor: prominent
            ? AppColors.maroon
            : Theme.of(context).colorScheme.surface,
        foregroundColor: prominent
            ? AppColors.surface
            : Theme.of(context).colorScheme.primary,
      ),
      onPressed: onPressed,
      icon: Icon(icon),
    ),
  );
}

class TravelStatisticsCard extends StatelessWidget {
  const TravelStatisticsCard({
    super.key,
    required this.visits,
    this.onTap,
    this.onRetry,
  });

  final AsyncSnapshot<Set<String>> visits;
  final VoidCallback? onTap;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final total = NepalDistrictDirectory.districts.length;
    final visited =
        visits.data
            ?.where((id) => NepalDistrictDirectory.byId(id) != null)
            .length ??
        0;
    final showValues =
        visits.hasData && visits.connectionState != ConnectionState.waiting;
    final stats = [
      (Icons.location_on_outlined, '$visited', 'Districts Visited'),
      (Icons.track_changes, '${total - visited}', 'Remain to Explore'),
      (
        Icons.bar_chart,
        '${(visited / total * 100).round()}%',
        'Exploration Progress',
      ),
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: AppShape.floating,
        boxShadow: AppShadows.floating,
      ),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: AppShape.floating,
        clipBehavior: Clip.antiAlias,
        child: visits.hasError
            ? ListTile(
                leading: const Icon(
                  Icons.error_outline,
                  color: AppColors.errorText,
                ),
                title: const Text('Could not load travel progress.'),
                subtitle: onRetry == null
                    ? null
                    : TextButton(
                        onPressed: onRetry,
                        child: const Text('Retry'),
                      ),
              )
            : InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 13,
                  ),
                  child: Column(
                    children: [
                      if (visits.connectionState == ConnectionState.waiting)
                        LinearProgressIndicator(
                          semanticsLabel: 'Loading travel statistics',
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      IntrinsicHeight(
                        child: Row(
                          children: [
                            for (final (index, stat) in stats.indexed) ...[
                              if (index > 0)
                                VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                  indent: 8,
                                  endIndent: 8,
                                ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3,
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        stat.$1,
                                        color: Theme.of(context)
                                            .colorScheme
                                            .primary,
                                        size: 20,
                                      ),
                                      Text(
                                        showValues ? stat.$2 : 'â€“',
                                        style: TextStyle(
                                          fontSize: 23,
                                          fontFeatures: [
                                            FontFeature.tabularFigures(),
                                          ],
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurface,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      Text(
                                        stat.$3,
                                        textAlign: TextAlign.center,
                                        style: AppType.caption.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            if (onTap != null &&
                                MediaQuery.sizeOf(context).width >= 365)
                              Icon(
                                Icons.chevron_right,
                                color: Theme.of(context).colorScheme.primary,
                                size: 18,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class DashboardSectionHeading extends StatelessWidget {
  const DashboardSectionHeading({
    super.key,
    required this.title,
    this.onSeeAll,
    this.icon,
  });
  final String title;
  final VoidCallback? onSeeAll;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (icon case final symbol?) ...[
          Icon(symbol, color: Theme.of(context).colorScheme.primary, size: 21),
          const SizedBox(width: 7),
        ],
        Expanded(
          child: Semantics(
            header: true,
            child: Text(
              title,
              style: AppType.section.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
        ),
        if (onSeeAll case final open?)
          TextButton(
            onPressed: open,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.primary,
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [Text('See All'), Icon(Icons.chevron_right, size: 18)],
            ),
          ),
      ],
    );
  }
}

class DashboardFeatureGrid extends StatelessWidget {
  const DashboardFeatureGrid({
    super.key,
    required this.features,
    required this.onSelected,
  });
  final List<(String, String, IconData, Color)> features;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            constraints.maxWidth < 315 ||
                MediaQuery.textScalerOf(context).scale(14) > 19
            ? 2
            : 3;
        const gap = AppSpace.gap;
        return Column(
          children: [
            for (var start = 0; start < features.length; start += columns) ...[
              if (start > 0) const SizedBox(height: gap),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (
                      var index = start;
                      index < start + columns && index < features.length;
                      index++
                    ) ...[
                      if (index > start) const SizedBox(width: gap),
                      Expanded(
                        child: _FeatureCard(
                          feature: features[index],
                          onTap: () => onSelected(index),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({required this.feature, required this.onTap});
  final (String, String, IconData, Color) feature;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: AppShape.card,
        boxShadow: AppShadows.subtle,
      ),
      child: Material(
        color: Theme.of(context).brightness == Brightness.dark
            ? Theme.of(context).colorScheme.surface
            : feature.$4,
        borderRadius: AppShape.card,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 115),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                DecoratedBox(
                  decoration: const BoxDecoration(
                    color: Color(0x99FFFDF9),
                    borderRadius: AppShape.control,
                  ),
                  child: SizedBox.square(
                    dimension: 36,
                    child: Icon(
                      feature.$3,
                      color: Theme.of(context).colorScheme.primary,
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  feature.$1,
                  textAlign: TextAlign.center,
                  style: AppType.cardTitle.copyWith(
                    color: Theme.of(context).colorScheme.onSurface,
                    letterSpacing: -.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  feature.$2,
                  textAlign: TextAlign.center,
                  style: AppType.caption.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DashboardDestinations extends StatefulWidget {
  const DashboardDestinations({
    super.key,
    this.districts,
    this.recommendations,
    this.onSeeAll,
    this.onOpen,
    this.browse = false,
  });
  final Stream<List<DistrictModel>>? districts;
  final Stream<Set<String>>? recommendations;
  final VoidCallback? onSeeAll;
  final ValueChanged<DistrictModel>? onOpen;
  final bool browse;

  @override
  State<DashboardDestinations> createState() => _DashboardDestinationsState();
}

class _DashboardDestinationsState extends State<DashboardDestinations> {
  bool _lessExploredOnly = false;

  @override
  Widget build(BuildContext context) {
    final personalized = widget.recommendations != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.browse)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DashboardSectionHeading(
              title: personalized ? 'Recommended for You' : 'Discover Nepal',
              icon: personalized ? Icons.auto_awesome : Icons.explore_outlined,
              onSeeAll: widget.onSeeAll,
            ),
          ),
        StreamBuilder<List<DistrictModel>>(
          stream: widget.districts,
          builder: (context, catalog) => StreamBuilder<Set<String>>(
            stream: widget.recommendations,
            builder: (context, recommended) {
              if (catalog.hasError ||
                  recommended.hasError ||
                  widget.districts == null) {
                return const ListTile(
                  title: Text('Destinations are unavailable right now.'),
                );
              }
              if (catalog.connectionState == ConnectionState.waiting ||
                  recommended.connectionState == ConnectionState.waiting) {
                return Padding(
                  padding: EdgeInsets.all(16),
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Loading destinations',
                    color: Theme.of(context).colorScheme.primary,
                  ),
                );
              }
              final candidates = catalog.data ?? const <DistrictModel>[];
              final ids = recommended.data ?? const <String>{};
              final matches = candidates.where(
                (district) =>
                    NepalDistrictDirectory.byId(district.id) != null &&
                    (!personalized || ids.contains(district.id)) &&
                    (!(widget.browse && _lessExploredOnly) ||
                        district.lessExplored == true),
              );
              final cards = (widget.browse ? matches : matches.take(12))
                  .toList();
              if (widget.browse) {
                final onOpen = widget.onOpen;
                return Padding(
                  padding: const EdgeInsets.all(AppSpace.gutter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile.adaptive(
                        key: const Key('browse-less-explored-only'),
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Less-explored districts only'),
                        value: _lessExploredOnly,
                        onChanged: (value) =>
                            setState(() => _lessExploredOnly = value),
                      ),
                      const SizedBox(height: AppSpace.compact),
                      if (cards.isEmpty)
                        const ListTile(
                          title: Text('No destinations available yet.'),
                        ),
                      for (final district in cards)
                        Padding(
                          padding: const EdgeInsets.only(bottom: AppSpace.gap),
                          child: _DestinationCard(
                            district: district,
                            onTap: onOpen == null
                                ? null
                                : () => onOpen(district),
                          ),
                        ),
                    ],
                  ),
                );
              }
              if (cards.isEmpty) {
                return ListTile(
                  title: Text(
                    personalized
                        ? 'No recommendations available yet.'
                        : 'No destinations available yet.',
                  ),
                );
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final available = constraints.maxWidth - 32;
                  final width = available >= 500
                      ? ((available - 20) / 3).clamp(150.0, 240.0)
                      : (constraints.maxWidth / 2.55).clamp(132.0, 240.0);
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpace.gutter,
                      6,
                      AppSpace.gutter,
                      18,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final district in cards)
                          Padding(
                            padding: EdgeInsets.only(
                              right: district == cards.last ? 0 : 10,
                            ),
                            child: SizedBox(
                              width: width,
                              child: _DestinationCard(
                                district: district,
                                onTap: widget.onOpen == null
                                    ? null
                                    : () => widget.onOpen!(district),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _DestinationCard extends StatelessWidget {
  const _DestinationCard({required this.district, this.onTap});
  final DistrictModel district;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final season = district.travelDetails['bestSeason']?.trim() ?? '';
    final category = district.experienceTypes.firstOrNull;
    final (icon, tint) = switch (category?.toLowerCase()) {
      'adventure' => (Icons.hiking, AppColors.green),
      'culture' ||
      'historical' => (Icons.account_balance_outlined, AppColors.sand),
      'religious/spiritual' => (
        Icons.temple_buddhist_outlined,
        AppColors.lavender,
      ),
      'food' => (Icons.restaurant_outlined, AppColors.rose),
      _ => (Icons.landscape_outlined, AppColors.blue),
    };
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: AppShape.card,
        boxShadow: AppShadows.standard,
      ),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: AppShape.card,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 76,
                width: double.infinity,
                child: ColoredBox(
                  color: tint,
                  child: Icon(
                    icon,
                    color: Theme.of(context).colorScheme.primary,
                    size: 30,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(AppSpace.gap),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      district.name,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (category != null)
                      Text(
                        category,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    if (district.lessExplored == true)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: LessExploredLabel(
                          key: ValueKey('less-explored-${district.id}'),
                        ),
                      ),
                    if (season.isNotEmpty &&
                        season != DistrictModel.unavailableInformation)
                      Text(
                        season,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class DashboardNavigation extends StatelessWidget {
  const DashboardNavigation({
    super.key,
    required this.selected,
    required this.onSelected,
  });
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    const items = [
      ('Home', Icons.home_outlined, Icons.home),
      ('Explore Places', Icons.landscape_outlined, Icons.landscape),
      ('Plan', Icons.calendar_month_outlined, Icons.calendar_month),
      ('Saved', Icons.bookmark_outline, Icons.bookmark),
      ('Profile', Icons.person_outline, Icons.person),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).scaffoldBackgroundColor,
        borderRadius: AppShape.navigation,
        boxShadow: AppShadows.standard,
      ),
      child: SafeArea(
        top: false,
        child: Material(
          color: Colors.transparent,
          borderRadius: AppShape.navigation,
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, item) in items.indexed)
                  Expanded(
                    flex: index == 1 ? 15 : 10,
                    child: Semantics(
                      selected: selected == index,
                      button: true,
                      child: InkWell(
                        onTap: () => onSelected(index),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 72),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 6,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 48,
                                  height: 32,
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: selected == index
                                          ? const Color(0xFFFBE1E3)
                                          : Colors.transparent,
                                      borderRadius: AppShape.control,
                                    ),
                                    child: Icon(
                                      selected == index ? item.$3 : item.$2,
                                      size: 26,
                                      color: selected == index
                                          ? Theme.of(context)
                                                .colorScheme
                                                .primary
                                          : const Color(0xFF624A45),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Expanded(
                                  child: Center(
                                    child: Text(
                                      item.$1,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        fontFamily: 'Showcase Poppins',
                                        fontSize: 12,
                                        height: 1.1,
                                        color: selected == index
                                            ? Theme.of(context)
                                                  .colorScheme
                                                  .primary
                                            : const Color(0xFF624A45),
                                        fontWeight: selected == index
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
