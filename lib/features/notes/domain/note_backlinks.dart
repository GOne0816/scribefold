import 'note.dart';
import 'note_link.dart';

bool _hasLink(Iterable<dynamic> delta, String target) => delta.any((op) {
  if (op is! Map || op['attributes'] is! Map) return false;
  final link = (op['attributes'] as Map)['link'];
  return link is String && linkedNoteId(link) == target;
});

List<Note> noteBacklinks(Iterable<Note> notes, String target) =>
    notes
        .where(
          (note) =>
              note.id != target &&
              !note.isLocked &&
              !note.isDeleted &&
              !note.isPurged &&
              note.blocks.any(
                (block) =>
                    _hasLink(block.delta, target) ||
                    (block.table?.rows.any(
                          (row) =>
                              row.any((cell) => _hasLink(cell.delta, target)),
                        ) ??
                        false),
              ),
        )
        .toList()
      ..sort((a, b) {
        final recency = b.updatedAt.compareTo(a.updatedAt);
        return recency == 0 ? a.id.compareTo(b.id) : recency;
      });
