import 'package:flutter/material.dart';

import 'library_sheet_frame.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/notes_controller.dart';
import '../domain/note.dart';
import '../../../app/visuals.dart';

Future<Note?> pickRelatedNote(BuildContext context, {String? excludeId}) =>
    showModalBottomSheet<Note>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _NotePicker(excludeId: excludeId),
    );

class _NotePicker extends ConsumerStatefulWidget {
  final String? excludeId;
  const _NotePicker({this.excludeId});
  @override
  ConsumerState<_NotePicker> createState() => _NotePickerState();
}

class _NotePickerState extends ConsumerState<_NotePicker> {
  String query = '';
  late final owner = ref.read(notesProvider.notifier).owner;
  @override
  Widget build(BuildContext context) {
    final notes = ref.watch(notesProvider);
    if (ref.read(notesProvider.notifier).owner != owner) {
      closeWorkspaceSheet(context);
      return const SizedBox.shrink();
    }
    final choices =
        notes
            .where(
              (n) =>
                  !n.isDeleted &&
                  !n.isPurged &&
                  n.id != widget.excludeId &&
                  n.displayTitle.toLowerCase().contains(query.toLowerCase()),
            )
            .toList()
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return LibrarySheetFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: 'Link to a note',
            subtitle:
                'Works across synced notes. Locked notes still need unlock.',
            closeLabel: 'Close note picker',
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => query = value),
            decoration: NexaUi.fieldDecoration(
              context,
              hintText: 'Find a note',
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: choices.isEmpty
                ? const Center(child: Text('No matching notes.'))
                : ListView.builder(
                    itemCount: choices.length,
                    itemBuilder: (_, i) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        choices[i].isLocked
                            ? Icons.lock_outline_rounded
                            : Icons.description_outlined,
                      ),
                      title: Text(
                        choices[i].displayTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: choices[i].isArchived
                          ? const Text('Archived')
                          : null,
                      onTap: () => Navigator.pop(context, choices[i]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
