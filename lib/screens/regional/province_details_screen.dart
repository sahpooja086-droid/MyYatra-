import 'package:flutter/material.dart';

import '../../models/province_progress_model.dart';
import '../../services/regional_progress_service.dart';
import '../common/app_ui.dart';
import 'province_progress_style.dart';

class ProvinceDetailsScreen extends StatefulWidget {
  const ProvinceDetailsScreen({
    super.key,
    required this.province,
    required this.service,
  });

  final String province;
  final RegionalProgressService service;

  @override
  State<ProvinceDetailsScreen> createState() => _ProvinceDetailsScreenState();
}

class _ProvinceDetailsScreenState extends State<ProvinceDetailsScreen> {
  late Stream<List<ProvinceProgress>> _progress = widget.service
      .watchProvinceProgress();

  void _retry() {
    setState(() => _progress = widget.service.watchProvinceProgress());
  }

  @override
  Widget build(BuildContext context) {
    return AppSectionScaffold(
      title: widget.province,
      body: StreamBuilder<List<ProvinceProgress>>(
        stream: _progress,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppErrorView(message: snapshot.error.toString()),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _retry,
                      style: FilledButton.styleFrom(
                        backgroundColor: Theme.of(context).colorScheme.primary,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final progress = snapshot.data!.where(
            (item) => item.province == widget.province,
          );
          if (progress.isEmpty) {
            return const AppEmptyState(
              icon: Icons.location_off_outlined,
              title: 'Province not found',
              message: 'This province is not part of the Nepal district data.',
            );
          }
          return _ProvinceBody(progress: progress.first);
        },
      ),
    );
  }
}

class _ProvinceBody extends StatelessWidget {
  const _ProvinceBody({required this.progress});

  final ProvinceProgress progress;

  @override
  Widget build(BuildContext context) {
    final style = ProvinceProgressStyle.of(progress.level);
    final unvisited = progress.unvisitedDistricts;
    final visited = progress.visitedDistricts;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: style.fill,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: style.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                progress.province,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF2B2024),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${progress.visitedCount}/${progress.totalCount} districts visited · '
                '${progress.percentage}%',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: style.accent,
                ),
              ),
              const SizedBox(height: 10),
              ProvinceProgressBar(progress: progress, height: 10),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Unvisited districts (${unvisited.length})',
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF2B2024),
          ),
        ),
        const SizedBox(height: 8),
        if (unvisited.isEmpty)
          Container(
            key: const ValueKey('province-all-visited'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: ProvinceProgressStyle.wellExplored.fill,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: ProvinceProgressStyle.wellExplored.border,
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.celebration_outlined, color: Color(0xFF2E7D32)),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Congratulations! You have visited all districts in this province!',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF2B2024),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (final district in unvisited)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: Theme.of(context).colorScheme.surface,
              child: ListTile(
                key: ValueKey('unvisited-${district.id}'),
                leading: const Icon(
                  Icons.place_outlined,
                  color: Color(0xFFB7791F),
                ),
                title: Text(
                  district.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Not visited yet'),
              ),
            ),
        if (visited.isNotEmpty) ...[
          const SizedBox(height: 20),
          Text(
            'Visited districts (${visited.length})',
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: Color(0xFF2B2024),
            ),
          ),
          const SizedBox(height: 8),
          for (final district in visited)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: Theme.of(context).colorScheme.surface,
              child: ListTile(
                key: ValueKey('visited-${district.id}'),
                leading: const Icon(
                  Icons.check_circle,
                  color: Color(0xFF2E7D32),
                ),
                title: Text(
                  district.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: const Text('Visited'),
              ),
            ),
        ],
      ],
    );
  }
}
