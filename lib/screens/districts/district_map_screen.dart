import 'package:flutter/material.dart';

import '../../data/nepal_district_boundaries.dart';
import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../auth/auth_widgets.dart';
import 'district_detail_screen.dart';

class DistrictMapScreen extends StatefulWidget {
  const DistrictMapScreen({
    super.key,
    required this.watchDistricts,
    required this.watchVisited,
    required this.onOpenDistrict,
    this.watchRecommendations,
  });

  final Stream<List<DistrictModel>> Function() watchDistricts;
  final Stream<Set<String>> Function() watchVisited;
  final Stream<Set<String>> Function()? watchRecommendations;
  final ValueChanged<NepalDistrict> onOpenDistrict;

  @override
  State<DistrictMapScreen> createState() => _DistrictMapScreenState();
}

class _DistrictMapScreenState extends State<DistrictMapScreen> {
  static const _unmarked = Color(0xFFEADCCE);
  static const _visitedColor = Color(0xFF287B69);
  static const _recommendedColor = AuthPalette.maroon;
  static const _both = Color(0xFF724586);

  final _transform = TransformationController();
  late final _districts = [...NepalDistrictDirectory.districts]
    ..sort((a, b) => a.name.compareTo(b.name));
  late var _boundaries = NepalDistrictBoundaries.load();
  late var _catalog = widget.watchDistricts();
  late var _visited = widget.watchVisited();
  late var _recommendations = widget.watchRecommendations?.call();
  NepalDistrict? _selected;
  Size? _projectedSize;
  NepalDistrictBoundaries? _projectedBoundaries;
  Map<String, Path> _paths = {};

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AuthPalette.cream,
    appBar: AppBar(
      title: const Text('District map'),
      backgroundColor: AuthPalette.maroon,
      foregroundColor: Colors.white,
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Explore Nepal', style: authHeadingStyle(fontSize: 30)),
        const SizedBox(height: 8),
        const Text(
          'Tap a district to explore it. Pinch to zoom and drag to move.',
        ),
        const SizedBox(height: 16),
        StreamBuilder<Set<String>>(
          stream: _visited,
          builder: (context, visited) => StreamBuilder<Set<String>>(
            stream: _recommendations,
            builder: (context, recommendations) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildMap(visited.data ?? {}, recommendations.data ?? {}),
                const SizedBox(height: 8),
                const Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  children: [
                    _Legend(_unmarked, 'Unmarked'),
                    _Legend(_visitedColor, 'Visited'),
                    _Legend(_recommendedColor, 'Recommended'),
                    _Legend(_both, 'Both'),
                  ],
                ),
                if (visited.hasError)
                  TextButton(
                    onPressed: () =>
                        setState(() => _visited = widget.watchVisited()),
                    child: const Text('Visits could not be loaded. Retry'),
                  ),
                if (_recommendations == null)
                  const Text('Recommendations are not available yet.')
                else if (recommendations.hasError)
                  TextButton(
                    onPressed: () => setState(
                      () => _recommendations = widget.watchRecommendations
                          ?.call(),
                    ),
                    child: const Text(
                      'Recommendations could not be loaded. Retry',
                    ),
                  ),
                const SizedBox(height: 12),
                DropdownButton<NepalDistrict>(
                  isExpanded: true,
                  value: _selected,
                  hint: const Text('Choose a district'),
                  items: [
                    for (final district in _districts)
                      DropdownMenuItem(
                        value: district,
                        child: Text(district.name),
                      ),
                  ],
                  onChanged: (district) => setState(() => _selected = district),
                ),
                if (_selected case final district?)
                  _buildSummary(
                    district,
                    recommendations.data?.contains(district.id) == true,
                  ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildMap(Set<String> visited, Set<String> recommended) => Card(
    margin: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    color: const Color(0xFFFFFCF5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        IconButton(
          tooltip: 'Reset map view',
          onPressed: () => _transform.value = Matrix4.identity(),
          icon: const Icon(
            Icons.center_focus_strong,
            color: AuthPalette.maroon,
          ),
        ),
        SizedBox(
          height: 260,
          child: FutureBuilder<NepalDistrictBoundaries>(
            future: _boundaries,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(
                      () => _boundaries = NepalDistrictBoundaries.load(),
                    ),
                    child: const Text('Map could not be loaded. Retry'),
                  ),
                );
              }
              final boundaries = snapshot.data;
              if (boundaries == null) {
                return const Center(child: CircularProgressIndicator());
              }
              return LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  if (_projectedSize != size ||
                      _projectedBoundaries != boundaries) {
                    _paths = boundaries.project(size);
                    _projectedSize = size;
                    _projectedBoundaries = boundaries;
                  }
                  return InteractiveViewer(
                    transformationController: _transform,
                    maxScale: 6,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (tap) {
                        for (final entry in _paths.entries) {
                          if (entry.value.contains(tap.localPosition)) {
                            setState(
                              () => _selected = NepalDistrictDirectory.byId(
                                entry.key,
                              ),
                            );
                            break;
                          }
                        }
                      },
                      child: RepaintBoundary(
                        child: CustomPaint(
                          size: size,
                          painter: _DistrictPainter(
                            paths: _paths,
                            selected: _selected?.id,
                            colors: {
                              for (final id in _paths.keys)
                                id: switch ((
                                  visited.contains(id),
                                  recommended.contains(id),
                                )) {
                                  (true, true) => _both,
                                  (true, false) => _visitedColor,
                                  (false, true) => _recommendedColor,
                                  _ => _unmarked,
                                },
                            },
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );

  Widget _buildSummary(NepalDistrict district, bool recommended) => Card(
    margin: const EdgeInsets.only(top: 12),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(district.name, style: authHeadingStyle(fontSize: 22)),
          Text(district.province),
          StreamBuilder<List<DistrictModel>>(
            stream: _catalog,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () =>
                      setState(() => _catalog = widget.watchDistricts()),
                  child: const Text('Summary unavailable. Retry'),
                );
              }
              final item = snapshot.data
                  ?.where((d) => d.id == district.id)
                  .firstOrNull;
              final details = item?.travelDetails;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item?.description.trim().isNotEmpty == true
                        ? item!.description
                        : DistrictModel.unavailableInformation,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (recommended &&
                      details != null &&
                      (details['festivals']?.trim().isNotEmpty == true ||
                          details['localFood']?.trim().isNotEmpty == true))
                    ExpansionTile(
                      title: const Text('Festivals and food'),
                      children: [DistrictCultureDetails(details: details)],
                    ),
                ],
              );
            },
          ),
          TextButton(
            onPressed: () => widget.onOpenDistrict(district),
            child: const Text('View district page'),
          ),
        ],
      ),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.label);
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(width: 12, height: 12, color: color),
      const SizedBox(width: 5),
      Text(label),
    ],
  );
}

class _DistrictPainter extends CustomPainter {
  const _DistrictPainter({
    required this.paths,
    required this.colors,
    this.selected,
  });
  final Map<String, Path> paths;
  final Map<String, Color> colors;
  final String? selected;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint();
    final border = Paint()
      ..color = const Color(0xFF826F66)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65;
    for (final entry in paths.entries) {
      final color = colors[entry.key]!;
      canvas.drawPath(entry.value, fill..color = color.withValues(alpha: 0.35));
      canvas.drawPath(entry.value, border..color = color);
    }
    final outline = paths[selected];
    if (outline != null) {
      canvas.drawPath(
        outline,
        border
          ..color = AuthPalette.ink
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_DistrictPainter oldDelegate) =>
      oldDelegate.paths != paths ||
      oldDelegate.colors != colors ||
      oldDelegate.selected != selected;
}
