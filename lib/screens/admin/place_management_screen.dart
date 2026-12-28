import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';

import '../../models/district_model.dart';
import '../../models/place_model.dart';
import '../../services/place_data_validator.dart';
import '../../services/place_service.dart';
import 'place_form_screen.dart';
import '../../data/nepal_district_directory.dart';
import 'admin_widgets.dart';

class PlaceManagementScreen extends StatefulWidget {
  const PlaceManagementScreen({
    super.key,
    this.districtsStream,
    this.districtsStreamFactory,
    this.initialDistricts = const [],
    this.initialPlaces = const [],
    this.placesStreamFactory,
    this.placeMutations,
    this.signOut,
    this.isAdministrator = false,
  });

  /// Injected district data keeps this screen independent from Firebase.
  final Stream<List<DistrictModel>>? districtsStream;
  final Stream<List<DistrictModel>> Function()? districtsStreamFactory;
  final List<DistrictModel> initialDistricts;

  /// Local records for preview mode and widget tests.
  final List<PlaceModel> initialPlaces;
  final Stream<List<PlaceModel>> Function()? placesStreamFactory;
  final PlaceService? Function()? placeMutations;
  final Future<void> Function()? signOut;
  final bool isAdministrator;

  @override
  State<PlaceManagementScreen> createState() => _PlaceManagementScreenState();
}

class _PlaceManagementScreenState extends State<PlaceManagementScreen> {
  static const Color maroon = AppColors.maroon;
  static const String allDistrictsLabel = 'All Districts';

  late Stream<List<DistrictModel>> _districtsStream;
  Stream<List<PlaceModel>>? _placesStream;
  List<DistrictModel> _loadedDistricts = const [];
  String? _selectedCategory;
  final TextEditingController _searchController = TextEditingController();
  String _selectedDistrictId = allDistrictsLabel;
  bool _deleting = false;

  PlaceService? get _mutations =>
      widget.isAdministrator && _placesStream != null
      ? widget.placeMutations?.call()
      : null;

  @override
  void initState() {
    super.initState();
    if (widget.isAdministrator) {
      _districtsStream =
          widget.districtsStreamFactory?.call() ??
          widget.districtsStream ??
          Stream.value(widget.initialDistricts);
      _placesStream = widget.placesStreamFactory?.call();
    }
  }

  @override
  void didUpdateWidget(covariant PlaceManagementScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isAdministrator != widget.isAdministrator ||
        oldWidget.placesStreamFactory != widget.placesStreamFactory) {
      _placesStream = widget.isAdministrator
          ? widget.placesStreamFactory?.call()
          : null;
    }
    if (widget.isAdministrator && !oldWidget.isAdministrator) {
      _districtsStream =
          widget.districtsStreamFactory?.call() ??
          widget.districtsStream ??
          Stream.value(widget.initialDistricts);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openForm({
    PlaceModel? place,
    required List<DistrictModel> districts,
  }) async {
    if (!widget.isAdministrator || _deleting) return;
    final service = _mutations;
    final result = await Navigator.of(context).push<PlaceModel>(
      MaterialPageRoute<PlaceModel>(
        builder: (_) => PlaceFormScreen(
          districts: districts,
          place: place,
          onSave: service == null
              ? null
              : (record) {
                  if (!mounted || _mutations != service) {
                    throw const PlaceServiceException(
                      'Verified emulator access is required to save places.',
                    );
                  }
                  return place == null
                      ? service.addPlace(record)
                      : service.updatePlace(record);
                },
        ),
      ),
    );
    if (!mounted || result == null) return;
    _showMessage(
      service == null
          ? 'Place data validated locally. It was NOT saved to Firestore.'
          : place == null
          ? 'Place added successfully.'
          : 'Place updated successfully.',
    );
  }

  Future<void> _confirmDelete(PlaceModel place) async {
    if (!widget.isAdministrator || _deleting) return;
    final service = _mutations;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          service == null ? 'Preview place deletion' : 'Delete place?',
        ),
        content: Text(
          service == null
              ? 'This is a preview only. ${place.name} will not be deleted or '
                    'changed in Firestore.'
              : 'Delete ${place.name} from Firestore?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(service == null ? 'Preview Delete' : 'Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _deleting) return;
    if (service == null) {
      _showMessage('Deletion preview confirmed. No place was deleted.');
      return;
    }
    if (_mutations != service) {
      _showMessage('Verified emulator access is required to delete places.');
      return;
    }
    setState(() => _deleting = true);
    try {
      await service.deletePlace(place.id);
      if (mounted) _showMessage('Place deleted successfully.');
    } on PlaceServiceException catch (error) {
      if (mounted) _showMessage(error.message);
    } on PlaceValidationException catch (error) {
      if (mounted) _showMessage(error.message);
    } catch (_) {
      if (mounted) _showMessage('Could not delete the place. Try again.');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  DistrictModel? _districtFor(String id, List<DistrictModel> districts) {
    for (final district in districts) {
      if (district.id == id) return district;
    }
    return null;
  }

  Widget _buildResults(
    List<DistrictModel> districts,
    List<PlaceModel> records,
  ) {
    final query = _searchController.text.trim().toLowerCase();
    final places = records
        .where((place) {
          final matchesSearch = place.name.trim().toLowerCase().contains(query);
          final matchesDistrict =
              _selectedDistrictId == allDistrictsLabel ||
              place.districtId == _selectedDistrictId;
          return matchesSearch &&
              matchesDistrict &&
              (_selectedCategory == null ||
                  place.category == _selectedCategory) &&
              (_placesStream != null ||
                  _districtFor(place.districtId, districts) != null);
        })
        .toList(growable: false);
    if (places.isEmpty) {
      final hasFilters =
          _searchController.text.trim().isNotEmpty ||
          _selectedDistrictId != allDistrictsLabel ||
          _selectedCategory != null;
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              hasFilters
                  ? _selectedCategory == null
                        ? 'No places match your search or district filter.'
                        : 'No places match the selected filters.'
                  : _placesStream != null
                  ? 'No places found in Firestore.'
                  : 'No place records are connected yet. Add and Edit are '
                        'available as local previews only.',
              key: const Key('place-empty-state'),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      key: const Key('place-results'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      sliver: SliverList.builder(
        itemCount: places.length,
        itemBuilder: (context, index) {
          final place = places[index];
          final district = _districtFor(place.districtId, districts);
          return Card(
            shape: adminCardShape,
            color: Theme.of(context).colorScheme.surface,
            child: ListTile(
              leading: AdminThumbnail(imageUrl: place.imageUrl),
              title: Text(place.name, style: adminHeading(context, 17)),
              subtitle: Text(
                district == null
                    ? 'District unavailable'
                    : '${place.category} · ${district.name} (${district.province})',
              ),
              trailing: Wrap(
                children: [
                  IconButton(
                    key: Key('edit-place-${place.id}'),
                    tooltip: _mutations == null
                        ? 'Preview edit place'
                        : 'Edit place',
                    onPressed: _deleting
                        ? null
                        : () => _openForm(place: place, districts: districts),
                    icon: Icon(
                      Icons.edit,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  IconButton(
                    key: Key('delete-place-${place.id}'),
                    tooltip: _mutations == null
                        ? 'Preview delete place'
                        : 'Delete place',
                    onPressed: _deleting ? null : () => _confirmDelete(place),
                    icon: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildPlaceList(List<DistrictModel> districts) {
    if (_placesStream == null) {
      return _buildResults(districts, widget.initialPlaces);
    }

    return StreamBuilder<List<PlaceModel>>(
      stream: _placesStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: CircularProgressIndicator(
                key: Key('place-list-loading'),
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          );
        }
        if (snapshot.hasError) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load places from Firestore.'),
                  TextButton.icon(
                    key: const Key('retry-place-list'),
                    onPressed: () => setState(() {
                      _placesStream = widget.placesStreamFactory?.call();
                    }),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        return _buildResults(districts, snapshot.data ?? const []);
      },
    );
  }

  Widget _buildDistrictStream() {
    return StreamBuilder<List<DistrictModel>>(
      stream: _districtsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Could not load districts for place management.'),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _districtsStream =
                          widget.districtsStreamFactory?.call() ??
                          widget.districtsStream ??
                          Stream.value(widget.initialDistricts);
                    }),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            ),
          );
        }
        if (snapshot.connectionState == ConnectionState.waiting) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: CircularProgressIndicator(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          );
        }
        _loadedDistricts = snapshot.data ?? const [];
        if (_selectedDistrictId != allDistrictsLabel &&
            !_loadedDistricts.any(
              (district) => district.id == _selectedDistrictId,
            )) {
          _selectedDistrictId = allDistrictsLabel;
        }
        return SliverMainAxisGroup(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                child: DropdownButtonFormField<String>(
                  key: const Key('place-district-filter'),
                  isExpanded: true,
                  initialValue: _selectedDistrictId,
                  decoration: InputDecoration(
                    labelText: 'Filter by district',
                    prefixIcon: Icon(
                      Icons.map,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: allDistrictsLabel,
                      child: Text(allDistrictsLabel),
                    ),
                    ..._loadedDistricts.map(
                      (district) => DropdownMenuItem(
                        value: district.id,
                        child: Tooltip(
                          message: district.name,
                          child: Text(
                            district.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _selectedDistrictId = value);
                    }
                  },
                ),
              ),
            ),
            _buildPlaceList(_loadedDistricts),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.isAdministrator) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: Text(
            'Administrator authorization is required to manage places.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return ShowcaseTheme(
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: adminAppBar(
          context,
          'Manage Places',
          actions: [
            IconButton(
              tooltip: 'Log out',
              onPressed:
                  widget.signOut ?? () => FirebaseAuth.instance.signOut(),
              icon: const Icon(Icons.logout),
            ),
          ],
        ),
        body: AdminPaper(
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _placesStream == null
                              ? 'Preview only: place records are not connected to Firestore.'
                              : _mutations == null
                              ? 'Live Firestore list. Add, Edit, and Delete are previews.'
                              : 'Place changes are saved to Firestore.',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.primary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                      child: TextField(
                        key: const Key('place-search-field'),
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Search places',
                          prefixIcon: Icon(
                            Icons.search,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          filled: true,
                          fillColor: Theme.of(context).colorScheme.surface,
                        ),
                      ),
                    ),
                    SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.gutter,
                      ),
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final category in <String?>[
                            null,
                            ...NepalDistrictDirectory.experienceCategories,
                          ])
                            Padding(
                              padding: const EdgeInsets.only(
                                right: AppSpace.compact,
                              ),
                              child: ChoiceChip(
                                label: Text(category ?? 'All'),
                                selected: _selectedCategory == category,
                                selectedColor: Theme.of(context)
                                    .colorScheme
                                    .primary,
                                labelStyle: TextStyle(
                                  color: _selectedCategory == category
                                      ? Theme.of(context).colorScheme.surface
                                      : Theme.of(context).colorScheme.primary,
                                ),
                                side: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .outlineVariant,
                                ),
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .surface,
                                onSelected: (_) => setState(
                                  () => _selectedCategory = category,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_deleting)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Deleting place',
                      ),
                  ],
                ),
              ),
              _buildDistrictStream(),
            ],
          ),
        ),
        floatingActionButton: MediaQuery.viewInsetsOf(context).bottom > 0
            ? null
            : FloatingActionButton.extended(
                key: const Key('add-place-button'),
                onPressed: _deleting
                    ? null
                    : () => _openForm(districts: _loadedDistricts),
                backgroundColor: maroon,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add),
                label: const Text('Add Place'),
              ),
      ),
    );
  }
}
