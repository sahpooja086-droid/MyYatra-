import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../data/nepal_district_boundaries.dart';
import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../models/district_visit_model.dart';
import '../../services/district_visits_service.dart';
import '../../services/district_rewards_service.dart';
import '../../widgets/less_explored_label.dart';
import 'district_challenges_screen.dart';
import 'district_badges_screen.dart';
import '../auth/auth_widgets.dart';
import '../common/app_ui.dart';

const LatLng _nepalCenter = LatLng(28.3949, 84.1240);

const Color _visitedFill = Color(0xFF90EE90);
const Color _visitedBorder = Color(0xFF4CAF50);
const Color _unvisitedFill = Color(0x33A482B7);
const Color _unvisitedBorder = Color(0x99A482B7);
const Color _selectedBorder = Color(0xFF8E2442);

class DistrictMapScreen extends StatefulWidget {
  const DistrictMapScreen({
    super.key,
    this.visitsService,
    this.boundaries,
    this.watchDistricts,
  });

  final DistrictVisitsService? visitsService;

  /// Optional preloaded boundaries. Defaults to loading the bundled GeoJSON.
  final List<DistrictBoundary>? boundaries;

  /// Optional catalog stream used to show the team's less-explored label.
  final Stream<List<DistrictModel>> Function()? watchDistricts;

  @override
  State<DistrictMapScreen> createState() => _DistrictMapScreenState();
}

class _DistrictMapScreenState extends State<DistrictMapScreen> {
  late final DistrictVisitsService _visitsService =
      widget.visitsService ?? FirestoreDistrictVisitsService();
  final MapController _mapController = MapController();
  final TextEditingController _searchController = TextEditingController();

  StreamSubscription<Map<String, DistrictVisitModel>>? _visitsSubscription;
  StreamSubscription<List<DistrictModel>>? _catalogSubscription;
  Map<String, DistrictVisitModel> _visits = const {};
  Set<String> _lessExploredIds = const {};
  String? _visitsError;
  List<DistrictBoundary>? _boundaries;
  String? _loadError;
  String? _selectedId;
  String _query = '';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final preloaded = widget.boundaries;
    if (preloaded != null) {
      _boundaries = preloaded;
    } else {
      _loadBoundaries();
    }
    _listenVisits();
    _listenCatalog();
  }

  @override
  void dispose() {
    _visitsSubscription?.cancel();
    _catalogSubscription?.cancel();
    _mapController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadBoundaries() async {
    try {
      final boundaries = await NepalDistrictBoundaries.load();
      if (!mounted) return;
      setState(() => _boundaries = boundaries);
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadError = error.toString());
    }
  }

  void _listenVisits() {
    _visitsSubscription = _visitsService.watchVisits().listen(
      (visits) {
        if (!mounted) return;
        setState(() {
          _visits = visits;
          _visitsError = null;
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() => _visitsError = error.toString());
      },
    );
  }

  void _listenCatalog() {
    final watch = widget.watchDistricts;
    if (watch == null) return;
    try {
      _catalogSubscription = watch().listen((districts) {
        if (!mounted) return;
        setState(() {
          _lessExploredIds = {
            for (final district in districts)
              if (district.lessExplored == true) district.id,
          };
        });
      }, onError: (Object _) {});
    } catch (_) {
      // The label is optional when catalog data is unavailable.
    }
  }

  bool _isLessExplored(String districtId) =>
      _lessExploredIds.contains(districtId);

  DistrictBoundary? get _selected {
    final boundaries = _boundaries;
    if (boundaries == null || _selectedId == null) return null;
    for (final district in boundaries) {
      if (district.id == _selectedId) return district;
    }
    return null;
  }

  DistrictBoundary? _boundaryById(String id) {
    final boundaries = _boundaries;
    if (boundaries == null) return null;
    for (final district in boundaries) {
      if (district.id == id) return district;
    }
    return null;
  }

  void _handleMapTap(LatLng point) {
    final boundaries = _boundaries;
    if (boundaries == null) return;
    for (final district in boundaries) {
      if (district.contains(point)) {
        _openVisitDialog(district);
        return;
      }
    }
    setState(() => _selectedId = null);
  }

  Future<void> _selectAndFocus(DistrictBoundary district) async {
    setState(() => _selectedId = district.id);
    _mapController.move(district.center, 9.5);
    await _openVisitDialog(district);
  }

  Future<void> _openVisitDialog(DistrictBoundary district) async {
    if (!mounted) return;
    setState(() => _selectedId = district.id);
    final result = await showDialog<_VisitDialogResult>(
      context: context,
      builder: (_) => _VisitDateDialog(
        district: district,
        existingVisit: _visits[district.id],
      ),
    );
    if (!mounted || result == null) return;
    if (result.remove) {
      await _removeVisit(district);
      return;
    }
    final date = result.date;
    if (date == null) return;
    await _saveVisit(district, date);
  }

  Future<void> _saveVisit(DistrictBoundary district, DateTime date) async {
    setState(() => _saving = true);
    try {
      await _visitsService.saveVisit(
        DistrictVisitModel(
          districtId: district.id,
          name: district.name,
          visitedAt: date,
        ),
      );
      final earned = (DistrictRewardFeatures.milestones ||
              DistrictRewardFeatures.challengeAwards)
          ? await DistrictRewardsService(
              auth: FirebaseAuth.instance,
              firestore: FirebaseFirestore.instance,
            ).awardForVisits((await _visitsService.getVisits()).values)
          : const <DistrictBadge>[];
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(earned.isEmpty
              ? '${district.name} marked as visited'
              : 'Badge earned: ${earned.map((badge) => badge.title).join(', ')}'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AuthPalette.errorText,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _removeVisit(DistrictBoundary district) async {
    setState(() => _saving = true);
    try {
      await _visitsService.removeVisit(district.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${district.name} marked as not visited'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString()),
          backgroundColor: AuthPalette.errorText,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        title: const Text('District map'),
        actions: [
          if (DistrictRewardFeatures.badgeCollection)
            IconButton(
              tooltip: 'My badges',
              icon: const Icon(Icons.workspace_premium_outlined),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => DistrictBadgesScreen(
                    service: DistrictRewardsService(
                      auth: FirebaseAuth.instance,
                      firestore: FirebaseFirestore.instance,
                    ),
                  ),
                ),
              ),
            ),
          if (DistrictRewardFeatures.challengeProgress)
            IconButton(
              tooltip: 'District challenges',
              icon: const Icon(Icons.flag_outlined),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => DistrictChallengesScreen(
                    visitsService: _visitsService,
                  ),
                ),
              ),
            ),
          Builder(
            builder: (context) => IconButton(
              tooltip: 'Search districts',
              onPressed: () => Scaffold.of(context).openEndDrawer(),
              icon: const Icon(Icons.search),
            ),
          ),
        ],
      ),
      endDrawer: _buildDistrictDrawer(),
      body: SafeArea(child: _buildBody()),
    );
  }

  Widget _buildBody() {
    if (_loadError != null) {
      return AppErrorView(message: _loadError!);
    }
    final boundaries = _boundaries;
    if (boundaries == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        _MapHeader(
          visitedCount: _visits.length,
          total: boundaries.length,
          error: _visitsError,
        ),
        Expanded(child: _buildMap(boundaries)),
      ],
    );
  }

  Widget _buildMap(List<DistrictBoundary> boundaries) {
    final selected = _selected;
    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _nepalCenter,
            initialZoom: 7.2,
            minZoom: 6,
            maxZoom: 14,
            onTap: (_, point) => _handleMapTap(point),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.example.myyatra',
              maxZoom: 19,
            ),
            PolygonLayer(
              polygons: [
                for (final district in boundaries)
                  for (final part in district.parts)
                    Polygon(
                      points: part.outer,
                      holePointsList: part.holes.isEmpty ? null : part.holes,
                      color: _visits.containsKey(district.id)
                          ? _visitedFill
                          : _unvisitedFill,
                      borderColor: district.id == _selectedId
                          ? _selectedBorder
                          : _visits.containsKey(district.id)
                          ? _visitedBorder
                          : _unvisitedBorder,
                      borderStrokeWidth: district.id == _selectedId ? 3 : 1,
                    ),
              ],
            ),
            const SimpleAttributionWidget(
              source: Text('© OpenStreetMap contributors'),
            ),
          ],
        ),
        if (selected != null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: _SelectedDistrictCard(
              district: selected,
              visit: _visits[selected.id],
              isLessExplored: _isLessExplored(selected.id),
              isSaving: _saving,
              onEdit: () => _openVisitDialog(selected),
            ),
          ),
      ],
    );
  }

  Widget _buildDistrictDrawer() {
    final boundaries = _boundaries ?? const <DistrictBoundary>[];
    final normalizedQuery = _query.trim().toLowerCase();
    final sections = <Widget>[];

    final visitedDistricts =
        _visits.values
            .where(
              (visit) =>
                  normalizedQuery.isEmpty ||
                  visit.name.toLowerCase().contains(normalizedQuery),
            )
            .toList()
          ..sort((a, b) => b.visitedAt.compareTo(a.visitedAt));

    if (visitedDistricts.isNotEmpty) {
      sections.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(
            'Visited districts (${_visits.length})',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFF2E7D32),
            ),
          ),
        ),
      );
      for (final visit in visitedDistricts) {
        final district = _boundaryById(visit.districtId);
        sections.add(
          ListTile(
            dense: true,
            leading: const Icon(
              Icons.check_circle,
              size: 20,
              color: Color(0xFF2E7D32),
            ),
            title: Text(visit.name),
            subtitle: Text('Visited on ${formatDate(visit.visitedAt)}'),
            onTap: () {
              Navigator.of(context).pop();
              if (district != null) _selectAndFocus(district);
            },
          ),
        );
      }
      sections.add(const Divider());
      sections.add(
        Padding(
          padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Text(
            'All districts',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      );
    }

    for (final province in NepalDistrictDirectory.provinces) {
      final districts =
          boundaries
              .where(
                (district) =>
                    district.province == province &&
                    (normalizedQuery.isEmpty ||
                        district.name.toLowerCase().contains(normalizedQuery)),
              )
              .toList()
            ..sort((a, b) => a.name.compareTo(b.name));
      if (districts.isEmpty) continue;
      sections
        ..add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              province,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        )
        ..addAll([
          for (final district in districts)
            ListTile(
              dense: true,
              leading: Icon(
                _visits.containsKey(district.id)
                    ? Icons.check_circle
                    : Icons.place_outlined,
                size: 20,
                color: _visits.containsKey(district.id)
                    ? const Color(0xFF2E7D32)
                    : null,
              ),
              title: Text(district.name),
              subtitle: _isLessExplored(district.id)
                  ? const Text(lessExploredLabelText)
                  : null,
              trailing: _isLessExplored(district.id)
                  ? IconButton(
                      tooltip: 'About less-explored label',
                      onPressed: () => showLessExploredInfo(context),
                      icon: const Icon(Icons.info_outline, size: 18),
                    )
                  : null,
              onTap: () {
                Navigator.of(context).pop();
                _selectAndFocus(district);
              },
            ),
        ]);
    }

    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  hintText: 'Search districts',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: sections.isEmpty
                  ? const Center(child: Text('No districts match your search.'))
                  : ListView(children: sections),
            ),
          ],
        ),
      ),
    );
  }
}

class _MapHeader extends StatelessWidget {
  const _MapHeader({
    required this.visitedCount,
    required this.total,
    this.error,
  });

  final int visitedCount;
  final int total;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$visitedCount of $total districts visited',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: const [
              _LegendSwatch(
                color: _visitedFill,
                border: _visitedBorder,
                label: 'Visited',
              ),
              SizedBox(width: 16),
              _LegendSwatch(
                color: _unvisitedFill,
                border: _unvisitedBorder,
                label: 'Not visited',
              ),
            ],
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(
              error!,
              style: const TextStyle(
                color: AuthPalette.errorText,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LegendSwatch extends StatelessWidget {
  const _LegendSwatch({
    required this.color,
    required this.border,
    required this.label,
  });

  final Color color;
  final Color border;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: color,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12)),
      ],
    );
  }
}

class _SelectedDistrictCard extends StatelessWidget {
  const _SelectedDistrictCard({
    required this.district,
    required this.visit,
    required this.isLessExplored,
    required this.isSaving,
    required this.onEdit,
  });

  final DistrictBoundary district;
  final DistrictVisitModel? visit;
  final bool isLessExplored;
  final bool isSaving;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final isVisited = visit != null;
    return Card(
      color: Theme.of(context).colorScheme.surface,
      elevation: 4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    district.name,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isVisited
                        ? 'Visited on ${formatDate(visit!.visitedAt)}'
                        : '${district.province} Province · Not visited',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  if (isLessExplored)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: LessExploredLabel(
                        key: ValueKey('visit-map-less-explored-${district.id}'),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            isSaving
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  )
                : ElevatedButton(
                    onPressed: onEdit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    ),
                    child: Text(isVisited ? 'Update' : 'Mark visited'),
                  ),
          ],
        ),
      ),
    );
  }
}

class _VisitDialogResult {
  const _VisitDialogResult.save(this.date) : remove = false;
  const _VisitDialogResult.remove() : date = null, remove = true;

  final DateTime? date;
  final bool remove;
}

class _VisitDateDialog extends StatefulWidget {
  const _VisitDateDialog({required this.district, this.existingVisit});

  final DistrictBoundary district;
  final DistrictVisitModel? existingVisit;

  @override
  State<_VisitDateDialog> createState() => _VisitDateDialogState();
}

class _VisitDateDialogState extends State<_VisitDateDialog> {
  late DateTime _selectedDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final existing = widget.existingVisit?.visitedAt;
    if (existing != null && !existing.isAfter(now)) {
      _selectedDate = existing;
    } else {
      _selectedDate = now;
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existingVisit;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.district.name),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              existing != null
                  ? 'Saved visit date: ${formatDate(existing.visitedAt)}. '
                        'Pick a new date to update it.'
                  : 'Select the date you visited this district.',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 300,
              child: CalendarDatePicker(
                initialDate: _selectedDate,
                firstDate: DateTime(1900),
                lastDate: DateTime.now(),
                onDateChanged: (date) => setState(() => _selectedDate = date),
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (existing != null)
          TextButton(
            onPressed: () =>
                Navigator.of(context).pop(const _VisitDialogResult.remove()),
            child: const Text(
              'Remove visit',
              style: TextStyle(color: AuthPalette.errorText),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () =>
              Navigator.of(context).pop(_VisitDialogResult.save(_selectedDate)),
          child: const Text('OK'),
        ),
      ],
    );
  }
}
