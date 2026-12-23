import 'package:flutter/material.dart';

import '../../models/province_progress_model.dart';
import '../../services/regional_progress_service.dart';
import '../common/app_ui.dart';
import 'province_details_screen.dart';
import 'province_progress_style.dart';

class RegionalProgressScreen extends StatefulWidget {
  const RegionalProgressScreen({super.key, this.service});

  final RegionalProgressService? service;

  @override
  State<RegionalProgressScreen> createState() => _RegionalProgressScreenState();
}

class _RegionalProgressScreenState extends State<RegionalProgressScreen> {
  late final RegionalProgressService _service =
      widget.service ?? RegionalProgressService();
  late Stream<List<ProvinceProgress>> _progress = _service
      .watchProvinceProgress();

  void _retry() {
    setState(() => _progress = _service.watchProvinceProgress());
  }

  void _openProvince(ProvinceProgress progress) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProvinceDetailsScreen(
          province: progress.province,
          service: _service,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppSectionScaffold(
      title: 'Regional Travel Progress',
      body: StreamBuilder<List<ProvinceProgress>>(
        stream: _progress,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _RegionalError(
              message: snapshot.error.toString(),
              onRetry: _retry,
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final provinces = snapshot.data!;
          return LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 960
                  ? 3
                  : constraints.maxWidth >= 640
                  ? 2
                  : 1;
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                children: [
                  _OverallSummary(provinces: provinces),
                  const SizedBox(height: 12),
                  const _LegendCard(),
                  const SizedBox(height: 12),
                  if (provinces.every((province) => province.visitedCount == 0))
                    const _NoVisitsNotice(),
                  if (provinces.every((province) => province.visitedCount == 0))
                    const SizedBox(height: 12),
                  _ProvinceGrid(
                    provinces: provinces,
                    columns: columns,
                    onSelected: _openProvince,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _OverallSummary extends StatelessWidget {
  const _OverallSummary({required this.provinces});

  final List<ProvinceProgress> provinces;

  @override
  Widget build(BuildContext context) {
    final total = provinces.fold<int>(0, (sum, p) => sum + p.totalCount);
    final visited = provinces.fold<int>(0, (sum, p) => sum + p.visitedCount);
    final fraction = total == 0 ? 0.0 : visited / total;
    final percentage = (fraction * 100).round();
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Across all 7 provinces',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              '$visited of $total districts visited · $percentage%',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: fraction,
                minHeight: 8,
                backgroundColor: const Color(0xFFF0E5DF),
                color: Theme.of(context).colorScheme.primary,
                semanticsLabel: 'Overall district progress',
                semanticsValue: '$percentage%',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LegendCard extends StatelessWidget {
  const _LegendCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'How to read the colours',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: Color(0xFF2B2024),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 8,
              children: [
                for (final style in ProvinceProgressStyle.all)
                  Tooltip(
                    message: style.description,
                    child: ProvinceLegendSwatch(style: style),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NoVisitsNotice extends StatelessWidget {
  const _NoVisitsNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF4EDF8),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFDCCBE6)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.info_outline,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'No visits recorded yet. Mark districts as visited to see your '
              'regional progress update.',
              style: TextStyle(color: Color(0xFF2B2024), fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProvinceGrid extends StatelessWidget {
  const _ProvinceGrid({
    required this.provinces,
    required this.columns,
    required this.onSelected,
  });

  final List<ProvinceProgress> provinces;
  final int columns;
  final ValueChanged<ProvinceProgress> onSelected;

  @override
  Widget build(BuildContext context) {
    const gap = 12.0;
    return Column(
      children: [
        for (var start = 0; start < provinces.length; start += columns) ...[
          if (start > 0) const SizedBox(height: gap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (
                  var index = start;
                  index < start + columns && index < provinces.length;
                  index++
                ) ...[
                  if (index > start) const SizedBox(width: gap),
                  Expanded(
                    child: _ProvinceCard(
                      progress: provinces[index],
                      onTap: () => onSelected(provinces[index]),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ProvinceCard extends StatelessWidget {
  const _ProvinceCard({required this.progress, required this.onTap});

  final ProvinceProgress progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = ProvinceProgressStyle.of(progress.level);
    return DecoratedBox(
      key: ValueKey('province-card-${progress.province}'),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1440202A),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: style.fill,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: style.border),
            ),
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        progress.province,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF2B2024),
                        ),
                      ),
                    ),
                    Text(
                      '${progress.percentage}%',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: style.accent,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Icon(Icons.chevron_right, color: style.accent),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${progress.visitedCount}/${progress.totalCount} districts visited',
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF6F6468),
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                ProvinceProgressBar(progress: progress),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.circle, size: 8, color: style.accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        style.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: style.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RegionalError extends StatelessWidget {
  const _RegionalError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 48,
              color: Color(0xFFB3261E),
            ),
            const SizedBox(height: 12),
            AppErrorView(message: message),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: onRetry,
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
}
