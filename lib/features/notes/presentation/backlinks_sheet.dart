import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/visuals.dart';
import '../application/notes_controller.dart';
import '../domain/note_backlinks.dart';
import 'library_sheet_frame.dart';

Future<String?> showBacklinks(
  BuildContext context,
  String noteId,
  String owner,
) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _BacklinksSheet(noteId: noteId, owner: owner),
);

class _BacklinksSheet extends ConsumerWidget {
  const _BacklinksSheet({required this.noteId, required this.owner});
  final String noteId, owner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(notesProvider);
    if (ref.read(notesProvider.notifier).owner != owner ||
        !notes.any(
          (note) => note.id == noteId && !note.isPurged && !note.isDeleted,
        )) {
      closeWorkspaceSheet(context);
      return const SizedBox.shrink();
    }
    final backlinks = noteBacklinks(notes, noteId);
    return LibrarySheetFrame(
      heightFraction: .56,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NexaSheetHeader(
            title: 'Backlinks',
            subtitle:
                '${backlinks.length} ${backlinks.length == 1 ? 'note links' : 'notes link'} here',
            leadingIcon: Icons.link_rounded,
            closeLabel: 'Close backlinks',
            onClose: () => Navigator.pop(context),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: backlinks.isEmpty
                ? const Center(
                    child: Text('Links from other notes will appear here.'),
                  )
                : ListView.builder(
                    itemCount: backlinks.length,
                    itemBuilder: (context, index) {
                      final note = backlinks[index];
                      final firstLine = note.preview.trim().split('\n').first;
                      return ListTile(
                        leading: Icon(
                          note.isArchived
                              ? Icons.inventory_2_outlined
                              : Icons.description_outlined,
                        ),
                        title: Text(
                          note.hasCardTitle || firstLine.isEmpty
                              ? note.displayTitle
                              : firstLine,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => Navigator.pop(context, note.id),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
