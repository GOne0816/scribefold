import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/notes_controller.dart';
import '../domain/note_backlinks.dart';
import 'library_sheet_frame.dart';
import 'note_sheet_frame.dart';

Future<String?> showBacklinks(
  BuildContext context,
  String noteId,
  String owner,
) => showEditorNoteSheet<String>(
  context,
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
    return NoteSheetFrame(
      title: 'Backlinks',
      icon: Icons.link_rounded,
      closeLabel: 'Close backlinks',
      body: backlinks.isEmpty
          ? const NoteSheetMessage('Links from other notes will appear here.')
          : ListView.builder(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              primary: false,
              itemCount: backlinks.length,
              itemBuilder: (context, index) =>
                  _BacklinkTile(backlink: backlinks[index]),
            ),
    );
  }
}

class _BacklinkTile extends StatelessWidget {
  const _BacklinkTile({required this.backlink});
  final NoteBacklink backlink;

  @override
  Widget build(BuildContext context) {
    final note = backlink.note;
    final preview = backlink.preview;
    final theme = Theme.of(context);
    final firstLine = note.preview.trim().split('\n').first;
    final title = note.hasCardTitle || firstLine.isEmpty
        ? note.displayTitle
        : firstLine;
    final snippet = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: preview.before),
          TextSpan(
            text: preview.label,
            style: TextStyle(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          TextSpan(text: preview.after),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodySmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
    final showTitle =
        note.hasCardTitle ||
        title != preview.before + preview.label + preview.after;
    return ListTile(
      leading: Icon(
        note.isArchived
            ? Icons.inventory_2_outlined
            : Icons.description_outlined,
        size: NoteSheetFrame.rowIconSize,
      ),
      title: showTitle
          ? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis)
          : snippet,
      subtitle: showTitle ? snippet : null,
      trailing: const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: () => Navigator.pop(context, note.id),
    );
  }
}
