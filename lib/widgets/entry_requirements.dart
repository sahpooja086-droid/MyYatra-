import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/entry_requirement.dart';

typedef EntryLoader = Future<List<Map<String, dynamic>>> Function();
typedef EntryPlace = ({String name, EntryLoader load});

/// Load only on demand, especially in multi-result planner lists.
class EntryRequirements extends StatelessWidget {
  const EntryRequirements({
    super.key,
    required this.parent,
    this.load,
    this.districtName,
    this.loadPlaces,
  });
  final DocumentReference<Map<String, dynamic>>? parent;
  final EntryLoader? load;
  final String? districtName;
  final Future<List<EntryPlace>> Function()? loadPlaces;

  static Future<List<Map<String, dynamic>>> fetch(
    DocumentReference<Map<String, dynamic>>? parent,
  ) async {
    if (parent == null) return [];
    final rows = await parent
        .collection('entryRequirements')
        .get(const GetOptions(source: Source.server));
    return rows.docs.map((d) => d.data()).toList();
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      builder: (_) => _RequirementsSheet(
        load: load ?? () => fetch(parent),
        districtName: districtName,
        loadPlaces: loadPlaces,
      ),
    ),
    child: Text(
      'Tickets and permits',
      style: TextStyle(color: Theme.of(context).colorScheme.primary),
    ),
  );
}

class _RequirementsSheet extends StatefulWidget {
  const _RequirementsSheet({
    required this.load,
    this.districtName,
    this.loadPlaces,
  });
  final EntryLoader load;
  final String? districtName;
  final Future<List<EntryPlace>> Function()? loadPlaces;
  @override
  State<_RequirementsSheet> createState() => _RequirementsSheetState();
}

class _RequirementsSheetState extends State<_RequirementsSheet> {
  // Scope reads to one sheet. Index zero always represents the district.
  Future<List<EntryPlace>>? _places;
  bool _showPlaces = false;
  final _reads = <int, Future<List<Map<String, dynamic>>>>{};
  int _index = 0;
  late EntryLoader _load = widget.load;

  Widget _destination(String district) {
    void request() => setState(() {
      _showPlaces = true;
      _places = null;
    });
    if (_showPlaces) _places ??= Future.sync(widget.loadPlaces!);
    return FutureBuilder<List<EntryPlace>>(
      future: _places,
      builder: (context, snapshot) {
        final places = snapshot.data;
        if (places == null || places.isEmpty) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$district district',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (snapshot.error != null || _places == null)
                TextButton.icon(
                  onPressed: request,
                  icon: const Icon(Icons.place_outlined),
                  label: Text(
                    snapshot.hasError
                        ? 'Could not load places. Retry'
                        : 'Choose a place',
                  ),
                )
              else if (places == null)
                const LinearProgressIndicator()
              else
                const Text('No places listed for this district.'),
            ],
          );
        }
        return DropdownButton<int>(
          isExpanded: true,
          itemHeight: null,
          value: _index,
          items: [
            for (final (i, name) in [
              '$district district',
              for (final p in places) p.name,
            ].indexed)
              DropdownMenuItem(value: i, child: Text(name)),
          ],
          onChanged: (i) {
            if (i == null || i == _index) return;
            setState(() {
              _index = i;
              _load = i == 0 ? widget.load : places[i - 1].load;
            });
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.all(22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tickets and permits',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        if (widget.districtName != null && widget.loadPlaces != null)
          _destination(widget.districtName!),
        FutureBuilder(
          key: ValueKey(_index),
          future: _reads.putIfAbsent(_index, () => Future.sync(_load)),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() {
                  _reads.remove(_index);
                }),
                child: const Text('Could not load requirements. Retry'),
              );
            }
            if (!snapshot.hasData) return const LinearProgressIndicator();
            final rows = snapshot.data!
                .map(EntryRequirement.parse)
                .whereType<EntryRequirement>()
                .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final kind in ['Ticket', 'Permit']) ...[
                  const Divider(height: 28),
                  Text(kind, style: Theme.of(context).textTheme.titleMedium),
                  if (!rows.any((r) => r.kind == kind))
                    const Text('Information Unavailable'),
                  for (final r in rows.where((r) => r.kind == kind)) ...[
                    const SizedBox(height: 10),
                    Text(
                      '${r.name} · ${r.visitor}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    if (r.outdated)
                      const Text(
                        'Information Unavailable · Outdated. Check the official source.',
                      )
                    else ...[
                      Text(
                        [r.status, if (r.price.isNotEmpty) r.price].join(' · '),
                      ),
                      for (final note in r.notes) Text(note),
                    ],
                    Text(
                      'Last verified ${r.verified.toIso8601String().split("T").first}',
                    ),
                    TextButton.icon(
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Open official source'),
                      onPressed: () async {
                        try {
                          await const MethodChannel('myyatra/entry-source')
                              .invokeMethod<void>('open', r.source);
                        } on Exception {
                          if (!context.mounted) return;
                          await showDialog<void>(
                            context: context,
                            builder: (dialog) => AlertDialog(
                              title: const Text('Could not open the browser'),
                              content: SelectableText(r.source),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(dialog),
                                  child: const Text('Close'),
                                ),
                              ],
                            ),
                          );
                        }
                      },
                    ),
                    SelectableText(
                      r.source,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 16),
                const Text(
                  'For unlisted visitor groups, check with the issuing authority.',
                ),
              ],
            );
          },
        ),
      ],
    ),
  );
}
