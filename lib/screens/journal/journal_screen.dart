import 'package:flutter/material.dart';

import '../../models/journal_entry_model.dart';
import '../../services/insights_service.dart';
import '../../services/personal_travel_service.dart';
import '../common/app_ui.dart';
import 'journal_editor.dart';

class JournalScreen extends StatefulWidget {
  const JournalScreen({super.key, this.service});

  final PersonalTravelService? service;

  @override
  State<JournalScreen> createState() => _JournalScreenState();
}

class _JournalScreenState extends State<JournalScreen> {
  late final PersonalTravelService _service =
      widget.service ?? PersonalTravelService();

  late var _entries = _service.watchJournalEntries();
  bool _deleting = false;

  Future<void> _openForm([JournalEntryModel? existing]) async {
    if (_deleting) return;
    final saved = await Navigator.push<JournalEntryModel>(
      context,
      MaterialPageRoute(
        builder: (_) => JournalEditor(service: _service, existing: existing),
      ),
    );
    if (saved != null && mounted) {
      TravelProfileSync.instance.request();
      final message = existing == null ? 'Entry saved' : 'Changes saved';
      final district = saved.districtId;
      if (district.isEmpty) {
        _show(message);
        return;
      }
      try {
        final visited = await _service.hasJournalVisit(district);
        if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            action: visited
                ? null
                : SnackBarAction(
                    label: 'Mark visited',
                    onPressed: () async {
                      try {
                        await _service.markJournalDistrictVisited(district);
                        _show('District marked visited');
                      } catch (_) {
                        _show(
                          'Could not mark the district visited. Your journal is saved.',
                        );
                      }
                    },
                  ),
          ),
        );
      } catch (_) {
        _show('$message. Could not check district visits.');
      }
    }
  }

  Future<void> _delete(JournalEntryModel entry) async {
    if (_deleting) return;
    setState(() => _deleting = true);
    try {
      if (!await confirmDelete(context, 'this journal entry permanently') ||
          !mounted) {
        return;
      }
      await _service.deleteJournalEntry(entry.id);
      TravelProfileSync.instance.request();
      _show('Entry deleted');
    } catch (error) {
      _show(error);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _show(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error.toString())));
  }

  @override
  Widget build(BuildContext context) {
    return AppSectionScaffold(
      title: 'My journal',
      floatingActionButton: FloatingActionButton(
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
        onPressed: _openForm,
        tooltip: 'Add journal entry',
        child: const Icon(Icons.add),
      ),
      body: StreamBuilder<List<JournalEntryModel>>(
        stream: _entries,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppErrorView(message: 'Could not load your journal.'),
                  TextButton.icon(
                    onPressed: () => setState(() {
                      _entries = _service.watchJournalEntries();
                    }),
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                ],
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final entries = snapshot.data!;
          if (entries.isEmpty) {
            return const AppEmptyState(
              icon: Icons.menu_book_outlined,
              title: 'Your journal is empty',
              message: 'Write down a memory from your travels.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final entry = entries[index];
              return Card(
                color: Theme.of(context).colorScheme.surface,
                child: ListTile(
                  title: Text(
                    entry.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    '${formatDate(entry.entryDate)}'
                    '${entry.districtId.isEmpty ? '' : ' · ${entry.districtId}'}'
                    '${entry.placeId.isEmpty ? '' : ' \u00b7 ${entry.placeId.split("--").last.replaceAll("-", " ")}'}'
                    '${entry.activities.isEmpty ? '' : '\nActivities: ${entry.activities}'}'
                    '${entry.body.isEmpty ? '' : '\n${entry.body}'}',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                  ),
                  isThreeLine:
                      entry.body.isNotEmpty || entry.activities.isNotEmpty,
                  onTap: () => _openForm(entry),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Edit journal entry',
                        onPressed: () => _openForm(entry),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'Delete journal entry',
                        onPressed: _deleting ? null : () => _delete(entry),
                        icon: Icon(
                          Icons.delete_outline,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
