import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../widgets/myyatra_logo.dart';
import '../auth/register_screen.dart' show showPrivacyPolicy;
import '../insights/journey_insights_screen.dart';
import '../journal/journal_screen.dart';
import '../photos/photos_screen.dart';
import '../reviews/my_reviews_screen.dart';
import '../settings/settings_screen.dart';
import '../settings/travel_habits_screen.dart';
import '../visits/district_map_screen.dart';
import '../visits/visits_screen.dart';
import 'dashboard_sections.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.onSignOut,
    this.authDisplayName,
    this.watchProfileName,
    this.watchVisited,
    this.watchDistricts,
    this.watchRecommendations,
    this.onRefreshAuthorization,
    this.onVisitedDistrictSetup,
    this.onExploreDistricts,
    this.onOpenDistrict,
    this.onOpenProfile,
  });

  final VoidCallback onSignOut;
  final String? authDisplayName;
  final Stream<String?> Function()? watchProfileName;
  final Stream<Set<String>> Function()? watchVisited;
  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final Stream<Set<String>> Function()? watchRecommendations;
  final VoidCallback? onRefreshAuthorization;
  final VoidCallback? onVisitedDistrictSetup;
  final Future<void> Function()? onExploreDistricts;
  final ValueChanged<DistrictModel>? onOpenDistrict;
  final VoidCallback? onOpenProfile;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  static const _features = [
    (
      'Explore Districts',
      'Discover places, culture and experiences',
      Icons.map_outlined,
      AppColors.rose,
    ),
    (
      'AI Recommendations',
      'Personalized places for your next trip',
      Icons.auto_awesome,
      AppColors.sand,
    ),
    (
      'Journey DNA',
      'Your unique travel personality',
      Icons.biotech_outlined,
      AppColors.lavender,
    ),
    (
      'Exploration Gap',
      "See what you're missing in Nepal",
      Icons.track_changes,
      AppColors.blue,
    ),
    (
      'Plan a Trip',
      'Create and manage your travel plan',
      Icons.calendar_month_outlined,
      AppColors.green,
    ),
    (
      'Favourites',
      'Your saved districts and places',
      Icons.bookmark_border,
      AppColors.blush,
    ),
    (
      'My Visits',
      'Places you have explored',
      Icons.place_outlined,
      AppColors.rose,
    ),
    (
      'District Map',
      'Mark districts you have visited',
      Icons.public,
      AppColors.blue,
    ),
    (
      'My Journal',
      'Private travel memories',
      Icons.menu_book_outlined,
      AppColors.lavender,
    ),
    (
      'My Photos',
      'Kept in your private folder',
      Icons.photo_library_outlined,
      AppColors.sand,
    ),
    (
      'My Reviews',
      'Public, display name only',
      Icons.reviews_outlined,
      AppColors.blush,
    ),
    (
      'Travel Habits',
      'Your frequency, style, and companions',
      Icons.luggage_outlined,
      AppColors.green,
    ),
    (
      'Settings',
      'Data use and privacy',
      Icons.settings_outlined,
      AppColors.rose,
    ),
  ];

  late final _profile = widget.watchProfileName?.call();
  late var _visits = widget.watchVisited?.call();
  late final _districts = widget.watchDistricts?.call();
  late final _recommendations = widget.watchRecommendations?.call();
  int _tab = 0;

  void _message(String title, [String message = 'Coming Soon']) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _push(WidgetBuilder builder) {
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder: builder));
  }

  Future<void> _explore() async {
    final open = widget.onExploreDistricts;
    if (open == null) {
      _message('Explore Districts', 'The district explorer is unavailable.');
      return;
    }
    final previous = _tab;
    setState(() => _tab = 1);
    await open();
    if (mounted) setState(() => _tab = previous);
  }

  void _openFeature(int index) {
    switch (index) {
      case 0:
        _explore();
      case 1 when _recommendations != null:
        _explore();
      case 2:
        _push((_) => const JourneyInsightsScreen(initialIndex: 0));
      case 3:
        _push((_) => const JourneyInsightsScreen(initialIndex: 1));
      case 4:
        setState(() => _tab = 3);
      case 6:
        _push((_) => const VisitsScreen());
      case 7:
        _push((_) => const DistrictMapScreen());
      case 8:
        _push((_) => const JournalScreen());
      case 9:
        _push((_) => const PhotosScreen());
      case 10:
        _push((_) => const MyReviewsScreen());
      case 11:
        _push((_) => const TravelHabitsScreen());
      case 12:
        _push((_) => const SettingsScreen());
      default:
        _message(_features[index].$1);
    }
  }

  void _directory() {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(title: const Text('Explore MyYatra')),
          body: SafeArea(
            child: ListView(
              children: [
                for (final (index, feature) in _features.indexed)
                  ListTile(
                    leading: Icon(feature.$3, color: AppColors.maroon),
                    title: Text(feature.$1),
                    subtitle: Text(feature.$2),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      Navigator.pop(routeContext);
                      _openFeature(index);
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _accountActions(String name, {bool drawer = false}) {
    void action(VoidCallback callback) {
      if (drawer) Navigator.of(context).pop();
      callback();
    }

    return [
      if (drawer)
        ListTile(
          leading: const Icon(Icons.account_circle_outlined),
          title: const Text('My Profile'),
          onTap: () => action(() => setState(() => _tab = 4)),
        )
      else
        Container(
          margin: const EdgeInsets.symmetric(vertical: AppSpace.gap),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppShape.card,
            boxShadow: AppShadows.standard,
          ),
          child: ListTile(
            leading: const CircleAvatar(
              backgroundColor: AppColors.rose,
              foregroundColor: AppColors.maroon,
              child: Icon(Icons.person_outline_rounded),
            ),
            title: Text(name, style: Theme.of(context).textTheme.titleMedium),
            subtitle: const Text('My Profile'),
          ),
        ),
      ListTile(
        leading: const Icon(Icons.edit_outlined),
        title: const Text('Edit Profile'),
        onTap: () =>
            action(widget.onOpenProfile ?? () => _message('Edit Profile')),
      ),
      ListTile(
        leading: const Icon(Icons.bar_chart),
        title: const Text('Travel History'),
        onTap: () => action(() => setState(() => _tab = 2)),
      ),
      if (widget.onVisitedDistrictSetup case final setup?)
        ListTile(
          leading: const Icon(Icons.pin_drop_outlined),
          title: const Text('Set Up Visited Districts'),
          onTap: () => action(setup),
        ),
      ListTile(
        leading: const Icon(Icons.bookmark_border),
        title: const Text('Favourites'),
        onTap: () => action(() => _message('Favourites')),
      ),
      ListTile(
        leading: const Icon(Icons.settings_outlined),
        title: const Text('Settings'),
        onTap: () => action(() => _push((_) => const SettingsScreen())),
      ),
      ListTile(
        leading: const Icon(Icons.privacy_tip_outlined),
        title: const Text('Privacy Policy'),
        onTap: () => action(() => showPrivacyPolicy(context)),
      ),
      if (widget.onRefreshAuthorization case final refresh?)
        ListTile(
          leading: const Icon(Icons.refresh),
          title: const Text('Refresh authorization'),
          onTap: () => action(refresh),
        ),
      ListTile(
        leading: const Icon(Icons.logout, color: AppColors.maroon),
        title: const Text('Sign out'),
        onTap: () => action(widget.onSignOut),
      ),
    ];
  }

  Widget _journey(AsyncSnapshot<Set<String>> visits) {
    final ids = visits.data ?? const <String>{};
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DashboardSectionHeading(title: 'My Journey'),
        const SizedBox(height: AppSpace.gap),
        _statistics(visits),
        if (widget.onVisitedDistrictSetup case final setup?)
          TextButton.icon(
            onPressed: setup,
            icon: const Icon(Icons.pin_drop_outlined),
            label: const Text('Set Up Visited Districts'),
          ),
        if (visits.hasData && ids.isEmpty)
          const ListTile(
            title: Text('Your visited districts will appear here.'),
          ),
        for (final district in NepalDistrictDirectory.districts)
          if (ids.contains(district.id))
            ListTile(
              leading: const Icon(
                Icons.check_circle_outline,
                color: AppColors.maroon,
              ),
              title: Text(district.name),
              subtitle: Text(district.province),
            ),
      ],
    );
  }

  Widget _statistics(AsyncSnapshot<Set<String>> visits, {VoidCallback? onTap}) {
    return TravelStatisticsCard(
      visits: visits,
      onTap: onTap,
      onRetry: widget.watchVisited == null
          ? null
          : () {
              setState(() => _visits = widget.watchVisited!.call());
            },
    );
  }

  Widget _home(
    String name,
    bool loadingName,
    AsyncSnapshot<Set<String>> visits,
  ) {
    return ListView(
      key: const PageStorageKey('dashboard-home'),
      padding: const EdgeInsets.only(bottom: 20),
      children: [
        DashboardHero(
          name: name,
          loadingName: loadingName,
          statistics: _statistics(
            visits,
            onTap: () => setState(() => _tab = 2),
          ),
          onNotification: () =>
              _message('Notifications', 'No notifications to show.'),
          onProfile: () => setState(() => _tab = 4),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpace.gutter,
            AppSpace.gap,
            AppSpace.gutter,
            0,
          ),
          child: Column(
            children: [
              DashboardSectionHeading(
                title: 'Explore MyYatra',
                onSeeAll: _directory,
              ),
              DashboardFeatureGrid(
                features: _features,
                onSelected: _openFeature,
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        DashboardDestinations(
          districts: _districts,
          recommendations: _recommendations,
          onSeeAll: widget.onExploreDistricts == null ? null : _explore,
          onOpen: widget.onOpenDistrict,
        ),
      ],
    );
  }

  String? _name(String? value) {
    final name = value?.trim();
    return name == null || name.isEmpty || name.contains('@') ? null : name;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<String?>(
      stream: _profile,
      builder: (context, profile) {
        final name =
            _name(profile.data) ?? _name(widget.authDisplayName) ?? 'Traveller';
        return StreamBuilder<Set<String>>(
          stream: _visits,
          builder: (context, visits) => PopScope(
            canPop: _tab == 0 || _tab == 1,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && _tab > 1) setState(() => _tab = 0);
            },
            child: Scaffold(
              backgroundColor: AppColors.cream,
              drawer: Drawer(
                backgroundColor: AppColors.cream,
                child: SafeArea(
                  child: ListView(
                    children: [
                      const Center(
                        child: MyYatraLogo(size: MyYatraLogoSize.medium),
                      ),
                      ListTile(
                        leading: const Icon(Icons.map_outlined),
                        title: const Text('Explore Districts'),
                        onTap: () {
                          Navigator.of(context).pop();
                          _explore();
                        },
                      ),
                      ..._accountActions(name, drawer: true),
                    ],
                  ),
                ),
              ),
              body: SafeArea(
                bottom: false,
                child: IndexedStack(
                  index: _tab == 1 ? 0 : _tab,
                  children: [
                    _home(
                      name,
                      profile.connectionState == ConnectionState.waiting &&
                          _name(widget.authDisplayName) == null,
                      visits,
                    ),
                    const SizedBox.shrink(),
                    _journey(visits),
                    const Center(
                      child: ListTile(
                        leading: Icon(
                          Icons.calendar_month_outlined,
                          color: AppColors.maroon,
                        ),
                        title: Text('Plan a Trip'),
                        subtitle: Text('Coming Soon'),
                      ),
                    ),
                    ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        const DashboardSectionHeading(
                          title: 'Profile & Account',
                        ),
                        ..._accountActions(name),
                      ],
                    ),
                  ],
                ),
              ),
              bottomNavigationBar: DashboardNavigation(
                selected: _tab,
                onSelected: (index) {
                  if (index == 1) {
                    _explore();
                  } else {
                    setState(() => _tab = index);
                  }
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
