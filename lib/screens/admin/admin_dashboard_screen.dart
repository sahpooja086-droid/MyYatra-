import 'package:flutter/material.dart';

import '../../models/district_model.dart';
import '../../models/place_model.dart';
import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/showcase_widgets.dart';
import 'admin_widgets.dart';

class AdminDashboardScreen extends StatelessWidget {
  const AdminDashboardScreen({
    super.key,
    required this.onManageDistricts,
    required this.onManagePlaces,
    required this.onSignOut,
    this.onRefreshAuthorization,
    this.watchDistricts,
    this.watchPlaces,
  });

  final VoidCallback onManageDistricts;
  final VoidCallback onManagePlaces;
  final VoidCallback onSignOut;
  final VoidCallback? onRefreshAuthorization;
  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final Stream<List<PlaceModel>> Function()? watchPlaces;

  @override
  Widget build(BuildContext context) => ShowcaseTheme(
    child: Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: adminAppBar(
        context,
        'Admin Dashboard',
        actions: [
          if (onRefreshAuthorization case final refresh?)
            IconButton(
              tooltip: 'Refresh authorization',
              onPressed: refresh,
              icon: const Icon(Icons.refresh),
            ),
          IconButton(
            tooltip: 'Log out',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        child: Builder(
          builder: (drawerContext) => SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(AppSpace.gutter),
              children: [
                Text('Administration', style: adminHeading(context, 23)),
                ListTile(
                  leading: Icon(
                    Icons.map_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('District Management'),
                  onTap: () {
                    Navigator.pop(drawerContext);
                    onManageDistricts();
                  },
                ),
                ListTile(
                  leading: Icon(
                    Icons.place_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  title: const Text('Place Management'),
                  onTap: () {
                    Navigator.pop(drawerContext);
                    onManagePlaces();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
      body: AdminPaper(
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.all(AppSpace.gutter),
              sliver: SliverList.list(
                children: [
                  _Pair(
                    children: [
                      _ModuleCard(
                        label: 'Manage Districts',
                        icon: Icons.map_outlined,
                        onTap: onManageDistricts,
                      ),
                      _ModuleCard(
                        label: 'Manage Places',
                        icon: Icons.place_outlined,
                        onTap: onManagePlaces,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpace.section),
                  Text('Quick Stats', style: adminHeading(context, 21)),
                  const SizedBox(height: AppSpace.compact),
                  _Pair(
                    children: [
                      _CatalogCount<DistrictModel>(
                        label: 'Districts',
                        watch: watchDistricts,
                      ),
                      _CatalogCount<PlaceModel>(
                        label: 'Places',
                        watch: watchPlaces,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: EdgeInsets.all(AppSpace.gutter),
                  child: AdminLandscape(height: 120),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Pair extends StatelessWidget {
  const _Pair({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      if (constraints.maxWidth < 276 * scale) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            children.first,
            const SizedBox(height: AppSpace.gap),
            children.last,
          ],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: children.first),
            const SizedBox(width: AppSpace.gap),
            Expanded(child: children.last),
          ],
        ),
      );
    },
  );
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ShowcaseCard(
    onTap: onTap,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 30, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: AppSpace.compact),
        Text(
          label,
          style: adminHeading(context, 16),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

class _CatalogCount<T> extends StatefulWidget {
  const _CatalogCount({required this.label, required this.watch});
  final String label;
  final Stream<List<T>> Function()? watch;

  @override
  State<_CatalogCount<T>> createState() => _CatalogCountState<T>();
}

class _CatalogCountState<T> extends State<_CatalogCount<T>> {
  late Stream<List<T>>? _catalog = _watch();

  Stream<List<T>>? _watch() {
    try {
      return widget.watch?.call();
    } catch (error, trace) {
      return Stream.error(error, trace);
    }
  }

  @override
  void didUpdateWidget(covariant _CatalogCount<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.watch != widget.watch) _catalog = _watch();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<T>>(
    key: ObjectKey(_catalog),
    stream: _catalog,
    builder: (context, snapshot) => ShowcaseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.label, style: adminHeading(context, 17)),
          const SizedBox(height: AppSpace.compact),
          if (snapshot.hasError) ...[
            const Text('Could not load'),
            TextButton(
              onPressed: () => setState(() => _catalog = _watch()),
              child: Text('Retry ${widget.label.toLowerCase()}'),
            ),
          ] else if (_catalog == null)
            const Text('Unavailable')
          else if (snapshot.connectionState == ConnectionState.waiting)
            LinearProgressIndicator(
              color: Theme.of(context).colorScheme.primary,
            )
          else if (snapshot.hasData)
            Text(
              '${snapshot.requireData.length}',
              style: adminHeading(context, 25),
            )
          else
            const Text('Unavailable'),
        ],
      ),
    ),
  );
}
