import 'package:flutter/material.dart';

import '../../data/nepal_district_directory.dart';
import '../../models/journal_entry_model.dart';
import '../../models/place_model.dart';
import '../../services/personal_travel_service.dart';
import '../common/app_ui.dart';
import '../auth/auth_widgets.dart';

class JournalEditor extends StatefulWidget {
  const JournalEditor({super.key, required this.service, this.existing});
  final PersonalTravelService service;
  final JournalEntryModel? existing;
  @override
  State<JournalEditor> createState() => _JournalEditorState();
}

class _JournalEditorState extends State<JournalEditor> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _body = TextEditingController(text: widget.existing?.body);
  late final _activities = TextEditingController(
    text: widget.existing?.activities,
  );
  late var _date =
      widget.existing?.entryDate ?? DateUtils.dateOnly(DateTime.now());
  late var _district = widget.existing?.districtId ?? '';
  late var _place = widget.existing?.placeId ?? '';
  late Future<List<PlaceModel>>? _places =
      _district.isEmpty || NepalDistrictDirectory.byId(_district) == null
      ? null
      : widget.service.journalPlaces(_district);
  bool _saving = false, _dirty = false;
  String? _error;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _activities.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final existing = widget.existing;
    final entry = JournalEntryModel(
      id: existing?.id ?? '',
      title: _title.text.trim(),
      body: _body.text.trim(),
      activities: _activities.text.trim(),
      entryDate: _date,
      districtId: _district,
      placeId: _place,
      createdAt: existing?.createdAt,
    );
    try {
      if (existing == null) {
        await widget.service.addJournalEntry(entry);
      } else {
        await widget.service.updateJournalEntry(entry);
      }
      if (mounted) Navigator.pop(context, entry);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error is PersonalTravelException
              ? error.message
              : 'Could not save. Your draft is here. Try again.';
        });
      }
    }
  }

  Future<void> _leave() async {
    if (_saving) return;
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep writing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final districts = NepalDistrictDirectory.districts;
    final now = DateTime.now();
    final first = DateTime(1900);
    return PopScope<JournalEntryModel>(
      canPop: !_dirty && !_saving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: AppSectionScaffold(
        title: widget.existing == null ? 'New entry' : 'Edit entry',
        body: AbsorbPointer(
          absorbing: _saving,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Private journal',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextFormField(
                    controller: _title,
                    maxLength: 120,
                    decoration: const InputDecoration(labelText: 'Title'),
                    onChanged: (_) => setState(() => _dirty = true),
                    validator: (v) =>
                        v!.trim().isEmpty ? 'Enter a title' : null,
                  ),
                  TextFormField(
                    controller: _body,
                    minLines: 4,
                    maxLines: 10,
                    maxLength: 5000,
                    decoration: const InputDecoration(
                      labelText: 'Journal content',
                      alignLabelWithHint: true,
                      hintText: 'Optional if you choose a district',
                    ),
                    onChanged: (_) => setState(() => _dirty = true),
                    validator: (v) => v!.trim().isEmpty && _district.isEmpty
                        ? 'Write your entry'
                        : null,
                  ),
                  TextFormField(
                    controller: _activities,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Activities (optional)',
                    ),
                    onChanged: (_) => setState(() => _dirty = true),
                  ),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_today_outlined),
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _date.isBefore(first) || _date.isAfter(now)
                            ? now
                            : _date,
                        firstDate: first,
                        lastDate: now,
                      );
                      if (date != null && mounted) {
                        setState(() {
                          _date = date.isBefore(DateTime.utc(1900))
                              ? DateTime.utc(1900)
                              : date;
                          _dirty = true;
                        });
                      }
                    },
                    label: Text('Travel date · ${formatDate(_date)}'),
                  ),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: _district,
                    decoration: const InputDecoration(
                      labelText: 'District (optional)',
                    ),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('None')),
                      if (_district.isNotEmpty &&
                          NepalDistrictDirectory.byId(_district) == null)
                        DropdownMenuItem(
                          value: _district,
                          child: Text('Unavailable: $_district'),
                        ),
                      for (final d in districts)
                        DropdownMenuItem(
                          value: d.id,
                          child: Text(d.name, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      if (value == null || value == _district) return;
                      _dirty = true;
                      _district = value;
                      _place = '';
                      _places = value.isEmpty
                          ? null
                          : widget.service.journalPlaces(value);
                    }),
                  ),
                  if (_places != null)
                    FutureBuilder(
                      key: ValueKey(_district),
                      future: _places,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return TextButton(
                            onPressed: () => setState(() {
                              _places = widget.service.journalPlaces(_district);
                            }),
                            child: const Text('Places unavailable. Retry'),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const LinearProgressIndicator();
                        }
                        final places = snapshot.data!;
                        return DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: _place,
                          decoration: const InputDecoration(
                            labelText: 'Place (optional)',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: '',
                              child: Text('None'),
                            ),
                            if (_place.isNotEmpty &&
                                !places.any((p) => p.id == _place))
                              DropdownMenuItem(
                                value: _place,
                                child: Text('Unavailable: $_place'),
                              ),
                            for (final p in places)
                              DropdownMenuItem(
                                value: p.id,
                                child: Text(
                                  p.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) => setState(() {
                            _dirty = true;
                            _place = value ?? '';
                          }),
                        );
                      },
                    ),
                  const SizedBox(height: 20),
                  if (_error != null)
                    Text(
                      _error!,
                      style: const TextStyle(color: AuthPalette.errorText),
                    ),
                  if (_saving) const LinearProgressIndicator(),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                    ),
                    onPressed: _saving ? null : _save,
                    child: Text(
                      _saving
                          ? 'Saving…'
                          : widget.existing == null
                          ? 'Save entry'
                          : 'Save Changes',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
