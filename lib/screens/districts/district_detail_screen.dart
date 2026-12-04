import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../models/place_model.dart';
import '../../models/planning_preferences.dart' show formatNpr;
import '../auth/auth_widgets.dart';

class DistrictDetailScreen extends StatefulWidget {
  const DistrictDetailScreen({
    super.key,
    required this.district,
    required this.watchDistrict,
    required this.watchPlaces,
    required this.watchVisited,
    this.onMarkVisited,
    this.onRecordPlaceVisit,
  });

  final NepalDistrict district;
  final Stream<DistrictModel?> Function() watchDistrict;
  final Stream<List<PlaceModel>> Function() watchPlaces;
  final Stream<Set<String>> Function() watchVisited;
  final Future<void> Function()? onMarkVisited;
  final Future<void> Function(String placeId, DateTime date, int rating)?
  onRecordPlaceVisit;

  @override
  State<DistrictDetailScreen> createState() => _DistrictDetailScreenState();
}

class _DistrictDetailScreenState extends State<DistrictDetailScreen> {
  late var _district = widget.watchDistrict();
  late var _places = widget.watchPlaces();
  late var _visited = widget.watchVisited();
  bool _saving = false;

  Future<void> _markVisited() async {
    final save = widget.onMarkVisited;
    if (save != null) await _saveVisit(save);
  }

  Future<void> _recordPlaceVisit(List<PlaceModel> places) async {
    final save = widget.onRecordPlaceVisit;
    if (save == null || _saving) return;
    final selection = await showDialog<(String, DateTime, int)>(
      context: context,
      builder: (_) => _PlaceVisitDialog(places: places),
    );
    if (!mounted || selection == null) return;
    final (place, date, rating) = selection;
    await _saveVisit(() => save(place, date, rating));
  }

  Future<void> _saveVisit(Future<void> Function() save) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await save();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Visit recorded.')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is FirebaseException && error.code == 'permission-denied'
                  ? 'Your account does not have permission to record this visit.'
                  : 'Could not record the visit. Try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final district = widget.district;
    return Scaffold(
      backgroundColor: AuthPalette.cream,
      appBar: AppBar(
        title: Text(district.name),
        backgroundColor: AuthPalette.maroon,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            district.province,
            style: const TextStyle(color: AuthPalette.maroon),
          ),
          const SizedBox(height: 4),
          Text(district.name, style: authHeadingStyle()),
          const SizedBox(height: 16),
          StreamBuilder<Set<String>>(
            stream: _visited,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () =>
                      setState(() => _visited = widget.watchVisited()),
                  child: const Text('Visit status unavailable. Retry'),
                );
              }
              if (!snapshot.hasData) {
                return const Text('Checking visit status…');
              }
              if (snapshot.data!.contains(district.id)) {
                return const Text(
                  'Visited',
                  style: TextStyle(
                    color: AuthPalette.maroon,
                    fontWeight: FontWeight.bold,
                  ),
                );
              }
              if (widget.onMarkVisited == null) {
                return const Text(
                  'Not visited. Recording visits is unavailable in this mode.',
                );
              }
              return AuthPrimaryButton(
                label: 'Mark as visited',
                onPressed: _markVisited,
                isLoading: _saving,
                trailingIcon: Icons.check_circle_outline,
              );
            },
          ),
          const SizedBox(height: 24),
          StreamBuilder<DistrictModel?>(
            stream: _district,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () =>
                      setState(() => _district = widget.watchDistrict()),
                  child: const Text(
                    'District information could not be loaded. Retry',
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final item = snapshot.data;
              final details = item?.travelDetails ?? const <String, String>{};
              final cost = details['estimatedCost'];
              final updated = item?.estimatedCostUpdatedAt;
              final structuredCost = item?.hasKnownCost == true
                  ? '${formatNpr(item!.estimatedCostMin!)} – '
                        '${formatNpr(item.estimatedCostMax!)}'
                  : null;
              final hasCost =
                  structuredCost != null || cost?.trim().isNotEmpty == true;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DistrictFact(title: 'About', value: item?.description),
                  _DistrictFact(
                    title: 'Experience types',
                    value: item?.experienceTypes.join(' · '),
                  ),
                  _DistrictFact(
                    title: 'Best season',
                    value: item?.hasKnownSeason == true
                        ? _seasonLabels(item!.seasonTags)
                        : details['bestSeason'],
                  ),
                  _DistrictFact(
                    title: 'Estimated cost range (NPR)',
                    value: structuredCost ?? (updated == null ? null : cost),
                    note: hasCost
                        ? updated == null
                              ? 'Cost update date unavailable'
                              : 'Cost updated ${MaterialLocalizations.of(context).formatMediumDate(updated.toLocal())}'
                        : null,
                  ),
                  _DistrictFact(
                    title: 'How to get there',
                    value: details['transportNotes'],
                  ),
                  if (details['safetyTips']?.trim().isNotEmpty == true)
                    _DistrictFact(
                      title: 'Safety tips',
                      value: details['safetyTips'],
                    ),
                  DistrictCultureDetails(details: details),
                ],
              );
            },
          ),
          StreamBuilder<List<PlaceModel>>(
            stream: _places,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  onPressed: () =>
                      setState(() => _places = widget.watchPlaces()),
                  child: const Text('Places could not be loaded. Retry'),
                );
              }
              final places = snapshot.data;
              if (places == null) return const Text('Loading places…');
              final selectablePlaces = places
                  .where((place) => place.districtId == district.id)
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Places to visit',
                    style: authHeadingStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 8),
                  if (selectablePlaces.isEmpty)
                    const Text('No places are listed for this district yet.'),
                  if (selectablePlaces.isNotEmpty &&
                      widget.onRecordPlaceVisit != null) ...[
                    AuthPrimaryButton(
                      label: 'Record a place visit',
                      onPressed: () => _recordPlaceVisit(selectablePlaces),
                      isLoading: _saving,
                      trailingIcon: Icons.place_outlined,
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final place in selectablePlaces)
                    _DistrictFact(
                      title: place.name,
                      value: place.description,
                      note: place.category.trim().isEmpty
                          ? null
                          : place.category,
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PlaceVisitDialog extends StatefulWidget {
  const _PlaceVisitDialog({required this.places});

  final List<PlaceModel> places;

  @override
  State<_PlaceVisitDialog> createState() => _PlaceVisitDialogState();
}

class _PlaceVisitDialogState extends State<_PlaceVisitDialog> {
  String? _placeId;
  int? _rating;
  DateTime _date = DateUtils.dateOnly(DateTime.now());

  Future<void> _chooseDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (mounted && date != null) setState(() => _date = date);
  }

  @override
  Widget build(BuildContext context) {
    final placeId = _placeId;
    final rating = _rating;
    return AlertDialog(
      backgroundColor: AuthPalette.cream,
      title: const Text('Record a place visit'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              initialValue: placeId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Place'),
              items: [
                for (final place in widget.places)
                  DropdownMenuItem(
                    value: place.id,
                    child: Text(place.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(() => _placeId = value),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: rating,
              decoration: const InputDecoration(labelText: 'Rating'),
              items: [
                for (var value = 1; value <= 5; value++)
                  DropdownMenuItem(
                    value: value,
                    child: Text('$value out of 5'),
                  ),
              ],
              onChanged: (value) => setState(() => _rating = value),
            ),
            TextButton.icon(
              onPressed: _chooseDate,
              icon: const Icon(Icons.calendar_today_outlined),
              label: Text(
                'Visit date: ${MaterialLocalizations.of(context).formatMediumDate(_date)}',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AuthPalette.maroon),
          onPressed: placeId == null || rating == null
              ? null
              : () => Navigator.pop(context, (placeId, _date, rating)),
          child: const Text('Save visit'),
        ),
      ],
    );
  }
}

String _seasonLabels(List<String> tags) => tags
    .map(
      (tag) => tag.isEmpty ? tag : '${tag[0].toUpperCase()}${tag.substring(1)}',
    )
    .join(' · ');

/// Reusable by recommendation previews, with absent sections omitted.
class DistrictCultureDetails extends StatelessWidget {
  const DistrictCultureDetails({super.key, required this.details});

  final Map<String, String> details;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (details['festivals']?.trim().isNotEmpty == true)
        _DistrictFact(title: 'Local festivals', value: details['festivals']),
      if (details['localFood']?.trim().isNotEmpty == true)
        _DistrictFact(title: 'Local food', value: details['localFood']),
    ],
  );
}

class _DistrictFact extends StatelessWidget {
  const _DistrictFact({required this.title, required this.value, this.note});

  final String title;
  final String? value;
  final String? note;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    color: Colors.white,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: AuthPalette.maroon,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value?.trim().isNotEmpty == true
                ? value!
                : DistrictModel.unavailableInformation,
          ),
          if (note != null)
            Text(note!, style: const TextStyle(color: AuthPalette.mutedText)),
        ],
      ),
    ),
  );
}
