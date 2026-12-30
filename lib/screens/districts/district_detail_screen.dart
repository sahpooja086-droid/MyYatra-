import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../models/place_model.dart';
import '../../widgets/entry_requirements.dart';
import '../../widgets/less_explored_label.dart';
import '../../widgets/showcase_widgets.dart';
import '../auth/auth_widgets.dart';

class DistrictDetailScreen extends StatefulWidget {
  const DistrictDetailScreen({
    super.key,
    required this.district,
    required this.watchDistrict,
    required this.watchPlaces,
    required this.watchVisited,
    this.watchCulturalInfo,
    this.onMarkVisited,
    this.onRecordPlaceVisit,
  });

  final NepalDistrict district;
  final Stream<DistrictModel?> Function() watchDistrict;
  final Stream<List<PlaceModel>> Function() watchPlaces;
  final Stream<Set<String>> Function() watchVisited;
  final Stream<DistrictCulturalInfo?> Function(String districtId)?
  watchCulturalInfo;
  final Future<void> Function()? onMarkVisited;
  final Future<void> Function(String placeId, DateTime date, int rating)?
  onRecordPlaceVisit;

  @override
  State<DistrictDetailScreen> createState() => _DistrictDetailScreenState();
}

class _DistrictDetailScreenState extends State<DistrictDetailScreen> {
  late Stream<DistrictModel?> _district;
  late Stream<List<PlaceModel>> _places;
  late Stream<Set<String>> _visited;
  bool _saving = false;

  NepalDistrict? get _canonicalDistrict {
    final canonical = NepalDistrictDirectory.byId(widget.district.id);
    if (canonical == null ||
        canonical.name != widget.district.name ||
        canonical.province != widget.district.province) {
      return null;
    }
    return canonical;
  }

  @override
  void initState() {
    super.initState();
    _refreshStreams();
  }

  @override
  void didUpdateWidget(covariant DistrictDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.district.id != widget.district.id ||
        oldWidget.watchDistrict != widget.watchDistrict ||
        oldWidget.watchPlaces != widget.watchPlaces ||
        oldWidget.watchVisited != widget.watchVisited) {
      _refreshStreams();
    }
  }

  void _refreshStreams() {
    if (_canonicalDistrict == null) return;
    _district = _watch(widget.watchDistrict);
    _places = _watch(widget.watchPlaces);
    _visited = _watch(widget.watchVisited);
  }

  Stream<T> _watch<T>(Stream<T> Function() create) {
    try {
      return create();
    } catch (error, stackTrace) {
      return Stream<T>.error(error, stackTrace);
    }
  }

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
    final district = _canonicalDistrict;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: Text(district?.name ?? 'District unavailable'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
      ),
      body: district == null
          ? const _DistrictMessage(
              key: Key('district-detail-invalid-id'),
              message: 'This district could not be opened.',
            )
          : _buildDistrictContent(district),
    );
  }

  Widget _buildDistrictContent(NepalDistrict district) {
    return SingleChildScrollView(
      key: const Key('district-detail-scroll-view'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            district.province,
            style: TextStyle(color: Theme.of(context).colorScheme.primary),
          ),
          const SizedBox(height: 4),
          Text(district.name, style: authHeadingStyle()),
          const SizedBox(height: 16),
          StreamBuilder<Set<String>>(
            stream: _visited,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  key: const Key('district-visited-retry'),
                  onPressed: () =>
                      setState(() => _visited = _watch(widget.watchVisited)),
                  child: const Text('Visit status unavailable. Retry'),
                );
              }
              if (!snapshot.hasData) {
                return const LinearProgressIndicator(
                  key: Key('district-visited-loading'),
                );
              }
              if (snapshot.data!.contains(district.id)) {
                return Text(
                  'Visited',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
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
                  key: const Key('district-info-retry'),
                  onPressed: () =>
                      setState(() => _district = _watch(widget.watchDistrict)),
                  child: const Text(
                    'District information could not be loaded. Retry',
                  ),
                );
              }
              if (!snapshot.hasData &&
                  snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(
                    key: Key('district-info-loading'),
                  ),
                );
              }
              final item = snapshot.data;
              if (item == null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _DistrictMessage(
                      key: Key('district-info-missing'),
                      message: 'District information is not available yet.',
                    ),
                    TextButton(
                      key: const Key('district-info-missing-retry'),
                      onPressed: () => setState(
                        () => _district = _watch(widget.watchDistrict),
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                );
              }
              if (item.id != district.id) {
                return const _DistrictMessage(
                  key: Key('district-info-id-mismatch'),
                  message: 'District data does not match this page. Please try again.',
                );
              }
              final details = item.travelDetails;
              final cost = details['estimatedCost'];
              final updated = item.estimatedCostUpdatedAt;
              final hasCost = cost?.trim().isNotEmpty == true;
              final experienceTypes = item.experienceTypes
                  .map((type) => type.trim())
                  .where((type) => type.isNotEmpty)
                  .toSet()
                  .join(' · ');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (item.lessExplored == true)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: LessExploredLabel(
                          key: ValueKey('detail-less-explored-${district.id}'),
                        ),
                      ),
                    ),
                  _DistrictFact(title: 'About', value: item.description),
                  _DistrictFact(
                    title: 'Experience types',
                    value: experienceTypes,
                  ),
                  _DistrictFact(
                    title: 'Best season',
                    value: details['bestSeason'],
                  ),
                  _DistrictFact(
                    title: 'Estimated cost range (NPR)',
                    value: updated == null ? null : cost,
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
                  DistrictCulturePanel(
                    districtId: district.id,
                    watchCulturalInfo: widget.watchCulturalInfo,
                  ),
                  EntryRequirements(parent: item.catalogRef),
                ],
              );
            },
          ),
          StreamBuilder<List<PlaceModel>>(
            stream: _places,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return TextButton(
                  key: const Key('district-places-retry'),
                  onPressed: () =>
                      setState(() => _places = _watch(widget.watchPlaces)),
                  child: const Text('Places could not be loaded. Retry'),
                );
              }
              final places = snapshot.data;
              if (places == null) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: CircularProgressIndicator(
                      key: Key('district-places-loading'),
                    ),
                  ),
                );
              }
              final districtPlaces = places
                  .where((place) => place.districtId == district.id)
                  .toList(growable: false);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Places to visit',
                    style: authHeadingStyle(fontSize: 22),
                  ),
                  const SizedBox(height: 8),
                  if (districtPlaces.isEmpty)
                    const _DistrictMessage(
                      key: Key('district-places-empty'),
                      message: 'No places are listed for this district yet.',
                    ),
                  if (districtPlaces.isNotEmpty &&
                      widget.onRecordPlaceVisit != null) ...[
                    AuthPrimaryButton(
                      label: 'Record a place visit',
                      onPressed: () => _recordPlaceVisit(districtPlaces),
                      isLoading: _saving,
                      trailingIcon: Icons.place_outlined,
                    ),
                    const SizedBox(height: 12),
                  ],
                  for (final place in districtPlaces)
                    _DistrictPlaceCard(place: place),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _DistrictMessage extends StatelessWidget {
  const _DistrictMessage({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Text(message, textAlign: TextAlign.center),
  );
}

class _DistrictPlaceCard extends StatelessWidget {
  const _DistrictPlaceCard({required this.place});

  final PlaceModel place;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    color: Theme.of(context).colorScheme.surface,
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShowcaseThumbnail(imageUrl: place.imageUrl, width: 76, height: 68),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  place.name.trim().isEmpty
                      ? DistrictModel.unavailableInformation
                      : place.name.trim(),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  place.description.trim().isEmpty
                      ? DistrictModel.unavailableInformation
                      : place.description.trim(),
                ),
                if (place.category.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    place.category.trim(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                EntryRequirements(parent: place.catalogRef),
              ],
            ),
          ),
        ],
      ),
    ),
  );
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
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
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
          onPressed: placeId == null || rating == null
              ? null
              : () => Navigator.pop(context, (placeId, _date, rating)),
          child: const Text('Save visit'),
        ),
      ],
    );
  }
}

class DistrictCulturePanel extends StatefulWidget {
  const DistrictCulturePanel({
    super.key,
    required this.districtId,
    required this.watchCulturalInfo,
  });

  final String districtId;
  final Stream<DistrictCulturalInfo?> Function(String districtId)?
  watchCulturalInfo;

  @override
  State<DistrictCulturePanel> createState() => _DistrictCulturePanelState();
}

class _DistrictCulturePanelState extends State<DistrictCulturePanel> {
  late Stream<DistrictCulturalInfo?> _culture;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void didUpdateWidget(covariant DistrictCulturePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.districtId != widget.districtId ||
        oldWidget.watchCulturalInfo != widget.watchCulturalInfo) {
      _refresh();
    }
  }

  void _refresh() {
    final watch = widget.watchCulturalInfo;
    if (watch == null) {
      _culture = const Stream.empty();
      return;
    }
    try {
      _culture = watch(widget.districtId);
    } catch (error, stackTrace) {
      _culture = Stream.error(error, stackTrace);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.watchCulturalInfo == null) return const SizedBox.shrink();
    return StreamBuilder<DistrictCulturalInfo?>(
      key: ValueKey('district-culture-${widget.districtId}'),
      stream: _culture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Cultural information is temporarily unavailable.'),
          );
        }
        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return const LinearProgressIndicator(
            key: Key('district-culture-loading'),
          );
        }
        final info = snapshot.data;
        if (info == null ||
            info.districtId != widget.districtId ||
            info.isEmpty) {
          return const SizedBox.shrink();
        }
        return DistrictCultureDetails(
          festivals: info.festivals,
          localFoods: info.localDishes,
        );
      },
    );
  }
}

/// Reusable by recommendation previews, with absent sections omitted.
class DistrictCultureDetails extends StatelessWidget {
  const DistrictCultureDetails({
    super.key,
    required this.festivals,
    required this.localFoods,
    this.legacyFestivalText,
    this.legacyFoodText,
  });

  final List<DistrictFestival> festivals;
  final List<DistrictLocalFood> localFoods;
  final String? legacyFestivalText;
  final String? legacyFoodText;

  @override
  Widget build(BuildContext context) {
    final hasLegacyFestivals = legacyFestivalText?.trim().isNotEmpty == true;
    final hasLegacyFoods = legacyFoodText?.trim().isNotEmpty == true;
    if (festivals.isEmpty &&
        localFoods.isEmpty &&
        !hasLegacyFestivals &&
        !hasLegacyFoods) {
      return const SizedBox.shrink();
    }
    return Card(
      key: const Key('district-cultural-information'),
      margin: const EdgeInsets.only(bottom: 12),
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cultural information',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontWeight: FontWeight.bold,
              ),
            ),
            if (festivals.isNotEmpty || hasLegacyFestivals) ...[
              const SizedBox(height: 12),
              Text('Festivals', style: Theme.of(context).textTheme.titleMedium),
              for (final festival in festivals) ...[
                const SizedBox(height: 6),
                Text(
                  '${festival.name} · ${festival.usualMonth}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (festival.description case final String description)
                  Text(description),
              ],
              if (hasLegacyFestivals)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(legacyFestivalText!.trim()),
                ),
            ],
            if (localFoods.isNotEmpty || hasLegacyFoods) ...[
              const SizedBox(height: 12),
              Text(
                'Local food',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final food in localFoods) ...[
                const SizedBox(height: 6),
                Text(
                  food.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (food.description case final String description)
                  Text(description),
              ],
              if (hasLegacyFoods)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(legacyFoodText!.trim()),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DistrictFact extends StatelessWidget {
  const _DistrictFact({required this.title, required this.value, this.note});

  final String title;
  final String? value;
  final String? note;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    color: Theme.of(context).colorScheme.surface,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: Theme.of(context).colorScheme.primary,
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
            Text(
              note!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    ),
  );
}
