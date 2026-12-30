import 'package:flutter/material.dart';

import '../../models/district_model.dart';
import '../districts/district_detail_screen.dart' show DistrictCultureDetails;

typedef LoadDistrictCulture = Future<DistrictCulturalInfo?> Function(
  String districtId,
);

class ExploreCultureScreen extends StatelessWidget {
  const ExploreCultureScreen({
    super.key,
    required this.watchDistricts,
    required this.loadCulturalInfo,
    this.onOpenDistrict,
  });

  final Stream<List<DistrictModel>> Function()? watchDistricts;
  final LoadDistrictCulture? loadCulturalInfo;
  final ValueChanged<DistrictModel>? onOpenDistrict;

  @override
  Widget build(BuildContext context) {
    final watch = watchDistricts;
    if (watch == null) {
      return const Center(
        child: Text('Cultural information is not available right now.'),
      );
    }
    late final Stream<List<DistrictModel>> districts;
    try {
      districts = watch();
    } catch (_) {
      return const Center(
        child: Text('Districts could not be loaded right now.'),
      );
    }
    return StreamBuilder<List<DistrictModel>>(
      stream: districts,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text('Districts could not be loaded right now.'),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final items = [...?snapshot.data]
          ..sort((left, right) => left.name.compareTo(right.name));
        if (items.isEmpty) {
          return const Center(child: Text('No districts are available yet.'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          itemBuilder: (context, index) => _CultureDistrictTile(
            district: items[index],
            loadCulturalInfo: loadCulturalInfo,
            onOpenDistrict: onOpenDistrict,
          ),
        );
      },
    );
  }
}

class _CultureDistrictTile extends StatefulWidget {
  const _CultureDistrictTile({
    required this.district,
    required this.loadCulturalInfo,
    required this.onOpenDistrict,
  });

  final DistrictModel district;
  final LoadDistrictCulture? loadCulturalInfo;
  final ValueChanged<DistrictModel>? onOpenDistrict;

  @override
  State<_CultureDistrictTile> createState() => _CultureDistrictTileState();
}

class _CultureDistrictTileState extends State<_CultureDistrictTile> {
  Future<DistrictCulturalInfo?>? _load;

  void _expand(bool expanded) {
    if (!expanded || _load != null) return;
    final fetch = widget.loadCulturalInfo;
    setState(() {
      _load = fetch == null
          ? Future<DistrictCulturalInfo?>.value(null)
          : Future.sync(() => fetch(widget.district.id));
    });
  }

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: ExpansionTile(
      key: ValueKey('explore-culture-${widget.district.id}'),
      onExpansionChanged: _expand,
      title: Text(widget.district.name),
      subtitle: Text(widget.district.province),
      trailing: widget.onOpenDistrict == null
          ? null
          : IconButton(
              tooltip: 'Open ${widget.district.name} details',
              onPressed: () => widget.onOpenDistrict!(widget.district),
              icon: const Icon(Icons.arrow_forward),
            ),
      children: [
        if (_load == null)
          const SizedBox.shrink()
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: FutureBuilder<DistrictCulturalInfo?>(
              future: _load,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LinearProgressIndicator(
                    key: Key('explore-culture-loading'),
                  );
                }
                if (snapshot.hasError) {
                  return const Text(
                    'Cultural information is temporarily unavailable.',
                  );
                }
                final info = snapshot.data;
                if (info == null ||
                    info.districtId != widget.district.id ||
                    info.isEmpty) {
                  return const Text(
                    'Cultural information is not available for this district yet.',
                  );
                }
                return DistrictCultureDetails(
                  festivals: info.festivals,
                  localFoods: info.localDishes,
                );
              },
            ),
          ),
      ],
    ),
  );
}
