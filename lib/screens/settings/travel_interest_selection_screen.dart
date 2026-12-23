import 'package:flutter/material.dart';

import '../../services/travel_interest_service.dart';
import '../../theme/app_theme.dart';
import '../auth/auth_widgets.dart';

class TravelInterestSelectionScreen extends StatefulWidget {
  const TravelInterestSelectionScreen({super.key, this.service});

  final TravelInterestService? service;

  @override
  State<TravelInterestSelectionScreen> createState() =>
      _TravelInterestSelectionScreenState();
}

class _TravelInterestSelectionScreenState
    extends State<TravelInterestSelectionScreen> {
  late final TravelInterestService _service =
      widget.service ?? FirestoreTravelInterestService();
  final Set<String> _selected = {};
  bool _loading = true;
  bool _saving = false;
  String? _loadError;
  String? _saveError;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _loadInterests();
  }

  Future<void> _loadInterests() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _validationError = null;
    });
    try {
      final saved = await _service.loadInterests();
      if (!mounted) return;
      setState(() {
        _selected
          ..clear()
          ..addAll(saved.where(travelInterestCategories.contains));
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = _loadErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _continue() async {
    if (_saving || _loading) return;
    if (_selected.isEmpty) {
      setState(
        () => _validationError =
            'Please select at least one travel interest to continue.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
      _validationError = null;
    });
    try {
      await _service.saveInterests(_selected);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _saveError = _saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _loadErrorMessage(Object error) {
    if (error is TravelInterestException) return error.message;
    if (error is StateError) return error.message.toString();
    return 'Travel interests could not be loaded. Check your connection and try again.';
  }

  String _saveErrorMessage(Object error) {
    if (error is TravelInterestException) return error.message;
    if (error is StateError) return error.message.toString();
    if (error is ArgumentError) return error.message.toString();
    return 'Travel interests could not be saved. Check your connection and try again.';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        title: const Text('Travel interests'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _loadError != null
                ? _loadFailure()
                : _selectionContent(),
          ),
        ),
      ),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(24, 12, 24, 16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 512),
                child: AuthPrimaryButton(
                  label: 'Continue',
                  isLoading: _saving,
                  onPressed: _continue,
                ),
              ),
            ),
    );
  }

  Widget _selectionContent() => ListView(
    padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
    children: [
      Text(
        'Choose your travel interests',
        style: authHeadingStyle(fontSize: 28),
      ),
      const SizedBox(height: 8),
      Text(
        'Select all the experiences that interest you. You can change them anytime.',
        style: TextStyle(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          fontSize: 15,
          height: 1.4,
        ),
      ),
      const SizedBox(height: 24),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final interest in travelInterestCategories)
            FilterChip(
              key: ValueKey('travel-interest-$interest'),
              label: Text(interest),
              selected: _selected.contains(interest),
              onSelected: _saving
                  ? null
                  : (selected) => setState(() {
                      if (selected) {
                        _selected.add(interest);
                      } else {
                        _selected.remove(interest);
                      }
                      _validationError = null;
                      _saveError = null;
                    }),
              selectedColor: Theme.of(context).colorScheme.primaryContainer,
              checkmarkColor: Theme.of(context).colorScheme.primary,
              side: BorderSide(
                color: _selected.contains(interest)
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.outlineVariant,
              ),
              labelStyle: TextStyle(
                color: _selected.contains(interest)
                    ? AppColors.deepMaroon
                    : Theme.of(context).colorScheme.onSurface,
                fontWeight: _selected.contains(interest)
                    ? FontWeight.w600
                    : FontWeight.w400,
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      Text(
        '${_selected.length} selected',
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      if (_validationError case final message?) ...[
        const SizedBox(height: 14),
        _MessageBanner(message: message, isError: true),
      ],
      if (_saveError case final message?) ...[
        const SizedBox(height: 14),
        _MessageBanner(message: message, isError: true),
      ],
    ],
  );

  Widget _loadFailure() => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _MessageBanner(message: _loadError!, isError: true),
        const SizedBox(height: 12),
        TextButton(onPressed: _loadInterests, child: const Text('Retry')),
      ],
    ),
  );
}

class _MessageBanner extends StatelessWidget {
  const _MessageBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isError
            ? AppColors.errorFill
            : Theme.of(context).colorScheme.secondaryContainer,
        border: Border.all(
          color: isError
              ? AppColors.errorBorder
              : Theme.of(context).colorScheme.outlineVariant,
        ),
        borderRadius: AppShape.control,
      ),
      child: Text(
        message,
        style: TextStyle(
          color: isError
              ? AppColors.errorText
              : Theme.of(context).colorScheme.onSurface,
        ),
      ),
    ),
  );
}
