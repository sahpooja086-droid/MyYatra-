import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../theme/app_theme.dart';
import '../../theme/showcase_theme.dart';
import '../../widgets/showcase_widgets.dart';

import '../../controllers/district_management_controller.dart';
import '../../data/nepal_district_directory.dart';
import '../../models/district_model.dart';
import '../../models/place_model.dart';
import '../../services/district_data_validator.dart';
import '../../services/district_mutation_service.dart';
import '../../services/district_service.dart';
import '../../services/place_service.dart';
import 'district_form_screen.dart';
import 'place_management_screen.dart';
import 'admin_widgets.dart';

class DistrictManagementScreen extends StatefulWidget {
  const DistrictManagementScreen({
    super.key,
    this.districtsStream,
    this.districtsStreamFactory,
    this.placesStreamFactory,
    this.placeMutations,
    this.mutationService,
    this.signOut,
    this.onOpenDashboard,
    this.isAdministrator = false,
  });

  /// Optional stream for UI tests; production uses [DistrictService].
  final Stream<List<DistrictModel>>? districtsStream;

  /// Optional factory allows injected streams to be recreated when retried.
  final Stream<List<DistrictModel>> Function()? districtsStreamFactory;
  final Stream<List<PlaceModel>> Function()? placesStreamFactory;
  final PlaceService? Function()? placeMutations;

  /// Optional mutation service for isolated test or explicitly enabled builds.
  /// The production [AuthGate] does not provide a write service.
  final DistrictMutationService? mutationService;
  final Future<void> Function()? signOut;

  /// Lets an administrator open their personal traveller dashboard.
  final VoidCallback? onOpenDashboard;
  final bool isAdministrator;

  @override
  State<DistrictManagementScreen> createState() =>
      _DistrictManagementScreenState();
}

class _DistrictManagementScreenState extends State<DistrictManagementScreen> {
  static const Color maroon = AppColors.maroon;
  static const String allProvincesLabel = 'All Provinces';

  late Stream<List<DistrictModel>> _districtsStream;
  List<DistrictModel> _latestDistricts = const [];
  DistrictManagementController? _controller;
  final TextEditingController _searchController = TextEditingController();
  String _selectedProvince = allProvincesLabel;

  @override
  void initState() {
    super.initState();
    if (widget.isAdministrator) {
      _districtsStream = _createDistrictsStream();
    }
    _configureController();
  }

  @override
  void didUpdateWidget(covariant DistrictManagementScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isAdministrator &&
        (!oldWidget.isAdministrator ||
            oldWidget.districtsStream != widget.districtsStream ||
            oldWidget.districtsStreamFactory !=
                widget.districtsStreamFactory)) {
      _districtsStream = _createDistrictsStream();
    }
    if (oldWidget.isAdministrator != widget.isAdministrator ||
        oldWidget.mutationService != widget.mutationService) {
      _configureController();
    }
  }

  Stream<List<DistrictModel>> _createDistrictsStream() {
    return widget.districtsStreamFactory?.call() ??
        widget.districtsStream ??
        DistrictService().getDistricts();
  }

  void _configureController() {
    _controller?.removeListener(_onControllerChanged);
    _controller?.dispose();
    _controller = null;

    final mutationService = widget.mutationService;
    if (widget.isAdministrator && mutationService != null) {
      _controller = DistrictManagementController(
        isAdministrator: true,
        service: mutationService,
      )..addListener(_onControllerChanged);
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _controller?.removeListener(_onControllerChanged);
    _controller?.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (mounted) setState(() {});
  }

  List<DistrictModel> _filterDistricts(List<DistrictModel> districts) {
    final query = _searchController.text.trim().toLowerCase();
    final provinceFilter = _selectedProvince.toLowerCase();

    return districts.where((district) {
      final name = district.name.trim().toLowerCase();
      final province = district.province.trim().toLowerCase();
      final matchesName = query.isEmpty || name.contains(query);
      final matchesProvince =
          _selectedProvince == allProvincesLabel || province == provinceFilter;
      return matchesName && matchesProvince;
    }).toList();
  }

  void _retryLoadingDistricts() {
    setState(() {
      _districtsStream = _createDistrictsStream();
    });
  }

  Future<void> _openDistrictForm({DistrictModel? district}) async {
    if (!widget.isAdministrator) return;
    final preview = await Navigator.of(context).push<DistrictModel>(
      MaterialPageRoute(
        builder: (_) => DistrictFormScreen(
          district: district,
          previewOnly: widget.mutationService == null,
          submitLabel: widget.mutationService == null
              ? 'Preview District'
              : district == null
              ? 'Add District'
              : 'Update District',
        ),
      ),
    );

    if (!mounted || preview == null) return;

    final controller = _controller;
    if (controller == null) {
      try {
        DistrictDataValidator.normalize(preview, isCreate: district == null);
        _showMessage(
          'District data validated locally. It was NOT saved to Firestore.',
        );
      } on DistrictValidationException catch (error) {
        _showMessage(error.message);
      }
      return;
    }

    final saved = district == null
        ? await controller.addDistrict(preview)
        : await controller.updateDistrict(preview);
    if (!mounted) return;
    _showMessage(controller.message ?? 'District operation failed.', saved);
  }

  void _showMessage(String message, [bool isSuccess = false]) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isSuccess ? Colors.green.shade700 : null,
      ),
    );
  }

  Future<void> _confirmDelete(DistrictModel district) async {
    if (!widget.isAdministrator) return;
    final hasMutationService = _controller != null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          hasMutationService ? 'Delete district?' : 'Preview district deletion',
        ),
        content: Text(
          hasMutationService
              ? 'Delete ${district.name} from the supplied district service? '
                    'This cannot be undone.'
              : 'This is a preview only. No Firestore data will be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(hasMutationService ? 'Delete' : 'Preview Delete'),
          ),
        ],
      ),
    );

    if (!mounted || confirmed != true) return;
    final controller = _controller;
    if (controller == null) {
      _showMessage('Delete was previewed. No data was deleted.');
      return;
    }

    final deleted = await controller.deleteDistrict(district.id);
    if (!mounted) return;
    _showMessage(controller.message ?? 'District operation failed.', deleted);
  }

  Widget _buildDistrictList(
    List<DistrictModel> districts, {
    required bool hasActiveFilters,
  }) {
    if (districts.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              hasActiveFilters
                  ? 'No districts match your search or province filter. '
                        'Try changing your search or selecting All Provinces.'
                  : 'No districts yet. District information will appear here '
                        'once it has been added.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 16,
              ),
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
      sliver: SliverList.builder(
        itemCount: districts.length,
        itemBuilder: (context, index) {
          final district = districts[index];

          return Card(
            shape: adminCardShape,
            color: Theme.of(context).colorScheme.surface,
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const ShowcaseThumbnail(width: 52, height: 48),
              title: Text(
                district.name.trim().isEmpty
                    ? 'District name unavailable'
                    : district.name.trim(),
                style: adminHeading(context, 17),
              ),
              subtitle: Text(
                district.province.trim().isEmpty
                    ? 'Province unavailable'
                    : '${district.province.trim()} Province',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: widget.mutationService == null
                        ? 'Preview district changes (not saved)'
                        : 'Edit district',
                    icon: Icon(
                      Icons.edit,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    onPressed: _controller?.isLoading == true
                        ? null
                        : () => _openDistrictForm(district: district),
                  ),
                  IconButton(
                    tooltip: widget.mutationService == null
                        ? 'Preview delete (not saved)'
                        : 'Delete district',
                    icon: Icon(
                      Icons.delete_outline,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    onPressed: _controller?.isLoading == true
                        ? null
                        : () => _confirmDelete(district),
                  ),
                ],
              ),
            ),
          );
        },
      ),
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
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off,
                      color: Theme.of(context).colorScheme.primary,
                      size: 40,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'We couldn’t load districts right now. Please check your '
                      'connection and try again.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _retryLoadingDistricts,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Retry'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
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

        final allDistricts = snapshot.data ?? const <DistrictModel>[];
        _latestDistricts = allDistricts;
        return _buildDistrictList(
          _filterDistricts(allDistricts),
          hasActiveFilters:
              _searchController.text.trim().isNotEmpty ||
              _selectedProvince != allProvincesLabel,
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
            'Administrator authorization is required to manage districts.',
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
          'Manage Districts',
          actions: [
            if (widget.onOpenDashboard != null)
              IconButton(
                key: const Key('open-dashboard'),
                tooltip: 'My travel dashboard',
                onPressed: widget.onOpenDashboard,
                icon: const Icon(Icons.explore_outlined),
              ),
            IconButton(
              key: const Key('open-place-management'),
              tooltip: widget.placesStreamFactory == null
                  ? 'Manage places (preview only)'
                  : 'Manage places',
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => PlaceManagementScreen(
                    isAdministrator: widget.isAdministrator,
                    signOut: widget.signOut,
                    districtsStreamFactory: widget.districtsStreamFactory,
                    placesStreamFactory: widget.placesStreamFactory,
                    placeMutations: widget.placeMutations,
                    initialDistricts: _latestDistricts,
                  ),
                ),
              ),
              icon: const Icon(Icons.place_outlined),
            ),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.mutationService == null
                                ? 'Read-only: Add, Edit, and Delete are previews; '
                                      'changes are not saved to Firestore.'
                                : 'District changes are saved to Firestore.',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                      child: TextField(
                        key: const Key('district-search-field'),
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: 'Search districts',
                          hintText: 'Enter a district name',
                          prefixIcon: Icon(
                            Icons.search,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          suffixIcon: _searchController.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.clear),
                                ),
                          filled: true,
                          fillColor: Theme.of(context).colorScheme.surface,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        key: const Key('district-province-filter'),
                        initialValue: _selectedProvince,
                        decoration: InputDecoration(
                          labelText: 'Filter by province',
                          prefixIcon: Icon(
                            Icons.map,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          filled: true,
                          fillColor: Theme.of(context).colorScheme.surface,
                        ),
                        items:
                            [
                                  allProvincesLabel,
                                  ...NepalDistrictDirectory.provinces,
                                ]
                                .map(
                                  (province) => DropdownMenuItem(
                                    value: province,
                                    child: Text(province),
                                  ),
                                )
                                .toList(),
                        onChanged: (province) {
                          if (province == null) return;
                          setState(() => _selectedProvince = province);
                        },
                      ),
                    ),
                    if (_controller?.isLoading == true)
                      LinearProgressIndicator(
                        color: Theme.of(context).colorScheme.primary,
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
                onPressed: _controller?.isLoading == true
                    ? null
                    : () => _openDistrictForm(),
                backgroundColor: maroon,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.add),
                label: const Text('Add District'),
              ),
      ),
    );
  }
}
