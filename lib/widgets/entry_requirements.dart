import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../models/entry_requirement.dart';
import '../theme/showcase_theme.dart';

/// Load only on demand, especially in multi-result planner lists.
class EntryRequirements extends StatelessWidget {
  const EntryRequirements({super.key, required this.parent, this.load});
  final DocumentReference<Map<String, dynamic>>? parent;
  final Future<List<Map<String, dynamic>>> Function()? load;
  Future<List<Map<String, dynamic>>> _fetch() async {
    if (load != null) return load!();
    if (parent == null) return [];
    final rows = await parent!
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
      backgroundColor: ShowcaseColors.paperCream,
      builder: (_) => _RequirementsSheet(load: _fetch),
    ),
    child: const Text(
      'Tickets and permits',
      style: TextStyle(color: ShowcaseColors.burgundy),
    ),
  );
}

class _RequirementsSheet extends StatefulWidget {
  const _RequirementsSheet({required this.load});
  final Future<List<Map<String, dynamic>>> Function() load;
  @override
  State<_RequirementsSheet> createState() => _RequirementsSheetState();
}

class _RequirementsSheetState extends State<_RequirementsSheet> {
  late var _rows = widget.load();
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
        FutureBuilder(
          future: _rows,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return TextButton(
                onPressed: () => setState(() {
                  _rows = widget.load();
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
                    SelectableText(
                      r.source,
                      style: const TextStyle(color: ShowcaseColors.burgundy),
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
