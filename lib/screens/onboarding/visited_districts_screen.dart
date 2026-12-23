import 'dart:async';

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

import '../../data/nepal_district_directory.dart';
import '../../widgets/myyatra_logo.dart';
import '../auth/auth_widgets.dart';

class VisitedDistrictsScreen extends StatefulWidget {
  const VisitedDistrictsScreen({
    super.key,
    required this.onSkip,
    required this.onFinish,
  });

  final FutureOr<void> Function() onSkip;

  /// Receives an immutable snapshot of the selected canonical district IDs.
  final FutureOr<void> Function(Set<String>) onFinish;

  @override
  State<VisitedDistrictsScreen> createState() => _VisitedDistrictsScreenState();
}

class _VisitedDistrictsScreenState extends State<VisitedDistrictsScreen> {
  final _search = TextEditingController();
  final _selectedIds = <String>{};
  bool _saving = false;
  bool _saveFailed = false;
  late final _districts = [...NepalDistrictDirectory.districts]
    ..sort((a, b) => a.name.compareTo(b.name));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _submit(FutureOr<void> Function() save) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _saveFailed = false;
    });
    try {
      await save();
    } catch (_) {
      if (mounted) setState(() => _saveFailed = true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final matches = _districts
        .where(
          (district) =>
              district.name.toLowerCase().contains(query) ||
              district.alternateNames.any(
                (name) => name.toLowerCase().contains(query),
              ),
        )
        .toList(growable: false);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Row(
          children: [
            MyYatraLogo(size: MyYatraLogoSize.compact, decorative: true),
            SizedBox(width: 10),
            Flexible(child: Text('Set up MyYatra')),
          ],
        ),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: CustomScrollView(
            key: const Key('visited-districts-scroll'),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                sliver: SliverList.list(
                  children: [
                    Text(
                      'Visited districts',
                      style: authHeadingStyle(fontSize: 30),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Select the districts you remember visiting.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: authInputDecoration(
                        hint: 'Search districts by name',
                        icon: Icons.search,
                        suffixIcon: _search.text.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'Clear search',
                                onPressed: () => setState(_search.clear),
                                icon: const Icon(Icons.close),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        '${_selectedIds.length} of ${_districts.length} selected',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (matches.isEmpty)
                const SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text('No districts match your search.'),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverList.builder(
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final district = matches[index];
                      return CheckboxListTile(
                        key: ValueKey(district.id),
                        value: _selectedIds.contains(district.id),
                        activeColor: Theme.of(context).colorScheme.primary,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(district.name),
                        subtitle: Text(district.province),
                        onChanged: _saving
                            ? null
                            : (checked) => setState(() {
                                if (checked == true) {
                                  _selectedIds.add(district.id);
                                } else {
                                  _selectedIds.remove(district.id);
                                }
                              }),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        child: Align(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 512),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_saveFailed)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Could not finish setup. Check your connection and try again.',
                      style: TextStyle(color: AppColors.errorText),
                    ),
                  ),
                Row(
                  children: [
                    TextButton(
                      onPressed: _saving ? null : () => _submit(widget.onSkip),
                      style: TextButton.styleFrom(
                        foregroundColor: Theme.of(context).colorScheme.primary,
                      ),
                      child: const Text('Skip'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: AuthPrimaryButton(
                        label: 'Finish Setup',
                        isLoading: _saving,
                        onPressed: () => _submit(
                          () => widget.onFinish(
                            Set<String>.unmodifiable(_selectedIds),
                          ),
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
