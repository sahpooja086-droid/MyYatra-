import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/planning_preferences.dart';
import '../auth/auth_widgets.dart';

class PlanningFormScreen extends StatefulWidget {
  const PlanningFormScreen({super.key, required this.onSave, this.initial});

  final PlanningPreferences? initial;
  final Future<void> Function(PlanningPreferences preferences) onSave;

  @override
  State<PlanningFormScreen> createState() => _PlanningFormScreenState();
}

class _PlanningFormScreenState extends State<PlanningFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _budgetMin;
  late final TextEditingController _budgetMax;
  late TravelSeasonPreference _season;
  TravelDistancePreference? _distance;
  NepalDistrict? _startingDistrict;
  String? _distanceError;
  String? _districtError;
  String? _saveError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _budgetMin = TextEditingController(
      text: initial == null ? '' : initial.budgetMin.toString(),
    );
    _budgetMax = TextEditingController(
      text: initial == null ? '' : initial.budgetMax.toString(),
    );
    _season = initial?.season ?? TravelSeasonPreference.any;
    _distance = initial?.distance;
    _startingDistrict = initial == null
        ? null
        : NepalDistrictDirectory.byId(initial.startingDistrictId);
  }

  @override
  void dispose() {
    _budgetMin.dispose();
    _budgetMax.dispose();
    super.dispose();
  }

  String? _validateBudget(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return 'Enter an amount';
    final amount = int.tryParse(text);
    if (amount == null) return 'Enter a whole number';
    if (amount < 0) return 'Use a positive amount';
    if (amount > PlanningPreferences.maxBudget) {
      return 'Keep it under 1,000,000';
    }
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final valid = _formKey.currentState?.validate() ?? false;
    final distance = _distance;
    final district = _startingDistrict;
    setState(() {
      _distanceError = distance == null
          ? 'Choose how far you are willing to travel.'
          : null;
      _districtError = district == null
          ? 'Choose your starting district.'
          : null;
      _saveError = null;
    });
    if (!valid || distance == null || district == null) return;

    final preferences = PlanningPreferences(
      budgetMin: int.parse(_budgetMin.text.trim()),
      budgetMax: int.parse(_budgetMax.text.trim()),
      distance: distance,
      season: _season,
      startingDistrictId: district.id,
      startingDistrictName: district.name,
    );
    final validation = PlanningPreferences.validate(preferences);
    if (validation != null) {
      setState(() => _saveError = validation);
      return;
    }

    setState(() => _saving = true);
    try {
      await widget.onSave(preferences);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(
        () =>
            _saveError = error is PlanningPreferencesException ? error.message : 'Could not save your preferences. Check your connection and try again.',
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _chooseDistrict() async {
    final chosen = await showDialog<NepalDistrict>(
      context: context,
      builder: (_) => _DistrictPickerDialog(selected: _startingDistrict),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _startingDistrict = chosen;
      _districtError = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AuthPalette.cream,
      appBar: AppBar(
        title: const Text('Plan your trip'),
        backgroundColor: AuthPalette.maroon,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
              children: [
                Text(
                  'Travel preferences',
                  style: authHeadingStyle(fontSize: 28),
                ),
                const SizedBox(height: 8),
                const Text(
                  'Tell MyYatra what you can afford and how far you can go. '
                  'Recommendations use these values as filters.',
                  style: TextStyle(color: AuthPalette.mutedText),
                ),
                const SizedBox(height: 24),
                const AuthFieldLabel('Budget range (NPR)'),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: const Key('planning-budget-min'),
                        controller: _budgetMin,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: authInputDecoration(
                          hint: 'Minimum',
                          icon: Icons.payments_outlined,
                        ),
                        validator: _validateBudget,
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 18,
                      ),
                      child: Text('to'),
                    ),
                    Expanded(
                      child: TextFormField(
                        key: const Key('planning-budget-max'),
                        controller: _budgetMax,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: authInputDecoration(
                          hint: 'Maximum',
                          icon: Icons.payments_outlined,
                        ),
                        validator: _validateBudget,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                const AuthFieldLabel('How far will you travel?'),
                SegmentedButton<TravelDistancePreference>(
                  key: const Key('planning-distance'),
                  showSelectedIcon: false,
                  emptySelectionAllowed: true,
                  segments: [
                    for (final distance in TravelDistancePreference.values)
                      ButtonSegment(
                        value: distance,
                        label: Text(distance.label),
                      ),
                  ],
                  selected: _distance == null ? const {} : {_distance!},
                  onSelectionChanged: (values) => setState(() {
                    _distance = values.isEmpty ? null : values.first;
                    _distanceError = null;
                  }),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Near is up to 100 km, Medium up to 250 km, Far has no limit.',
                  style: TextStyle(color: AuthPalette.mutedText, fontSize: 13),
                ),
                if (_distanceError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      _distanceError!,
                      style: const TextStyle(
                        color: AuthPalette.errorText,
                        fontSize: 12,
                      ),
                    ),
                  ),
                const SizedBox(height: 24),
                const AuthFieldLabel('Preferred season'),
                DropdownButtonFormField<TravelSeasonPreference>(
                  key: const Key('planning-season'),
                  initialValue: _season,
                  decoration: authInputDecoration(
                    hint: 'Season',
                    icon: Icons.wb_sunny_outlined,
                  ),
                  items: [
                    for (final season in TravelSeasonPreference.values)
                      DropdownMenuItem(
                        value: season,
                        child: Text(season.label),
                      ),
                  ],
                  onChanged: (value) => setState(
                    () => _season = value ?? TravelSeasonPreference.any,
                  ),
                ),
                const SizedBox(height: 24),
                const AuthFieldLabel('Starting district'),
                FormField<NepalDistrict>(
                  key: const Key('planning-starting-district'),
                  initialValue: _startingDistrict,
                  builder: (field) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _saving ? null : _chooseDistrict,
                        icon: const Icon(Icons.location_on_outlined),
                        label: Text(
                          _startingDistrict == null
                              ? 'Choose from 77 districts'
                              : '${_startingDistrict!.name} · ${_startingDistrict!.province}',
                          textAlign: TextAlign.center,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AuthPalette.ink,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          side: const BorderSide(
                            color: AuthPalette.fieldBorder,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                      if (_districtError != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _districtError!,
                            style: const TextStyle(
                              color: AuthPalette.errorText,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (_saveError != null) ...[
                  AuthErrorBanner(message: _saveError!),
                  const SizedBox(height: 16),
                ],
                AuthPrimaryButton(
                  key: const Key('planning-save-button'),
                  label: 'Save preferences',
                  trailingIcon: Icons.check,
                  isLoading: _saving,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DistrictPickerDialog extends StatefulWidget {
  const _DistrictPickerDialog({this.selected});

  final NepalDistrict? selected;

  @override
  State<_DistrictPickerDialog> createState() => _DistrictPickerDialogState();
}

class _DistrictPickerDialogState extends State<_DistrictPickerDialog> {
  final _search = TextEditingController();
  late final _districts = [...NepalDistrictDirectory.districts]
    ..sort((a, b) => a.name.compareTo(b.name));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final matches = _districts
        .where(
          (district) =>
              district.name.toLowerCase().contains(query) ||
              district.province.toLowerCase().contains(query) ||
              district.alternateNames.any(
                (name) => name.toLowerCase().contains(query),
              ),
        )
        .toList(growable: false);

    return AlertDialog(
      title: const Text('Starting district'),
      content: SizedBox(
        width: 420,
        height: 420,
        child: Column(
          children: [
            TextField(
              key: const Key('planning-district-search'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                hintText: 'Search by district or province',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: matches.isEmpty
                  ? const Center(child: Text('No districts match your search.'))
                  : ListView.builder(
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final district = matches[index];
                        return ListTile(
                          key: ValueKey('planning-district-${district.id}'),
                          selected: widget.selected?.id == district.id,
                          title: Text(district.name),
                          subtitle: Text(district.province),
                          trailing: widget.selected?.id == district.id
                              ? const Icon(
                                  Icons.check,
                                  color: AuthPalette.maroon,
                                )
                              : null,
                          onTap: () => Navigator.of(context).pop(district),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
