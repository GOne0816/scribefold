import 'note.dart';
import 'note_link.dart';

typedef BacklinkPreview = ({String before, String label, String after});

class NoteBacklink {
  const NoteBacklink(this.note, this.preview);
  final Note note;
  final BacklinkPreview preview;
}

BacklinkPreview _preview(String line, int start, int end) {
  const limitBefore = 42;
  const limitAfter = 72;
  final before = line.substring(0, start).trimLeft();
  final after = line.substring(end).trimRight();
  final contextBefore = before.runes.toList();
  final contextAfter = after.runes.take(limitAfter + 1).toList();
  return (
    before: contextBefore.length <= limitBefore
        ? before
        : '…${String.fromCharCodes(contextBefore.skip(contextBefore.length - limitBefore))}',
    label: line.substring(start, end),
    after: contextAfter.length <= limitAfter
        ? after
        : '${String.fromCharCodes(contextAfter.take(limitAfter))}…',
  );
}

bool _linksTo(Object? operation, String target) {
  if (operation is! Map || operation['attributes'] is! Map) return false;
  final link = (operation['attributes'] as Map)['link'];
  return link is String && linkedNoteId(link) == target;
}

BacklinkPreview? _linkedLine(Iterable<dynamic> delta, String target) {
  if (!delta.any((operation) => _linksTo(operation, target))) return null;
  final line = StringBuffer();
  int? start, end;
  for (final op in delta) {
    if (op is! Map) continue;
    final matches = _linksTo(op, target);
    final inserted = op['insert'];
    final text = inserted is String
        ? inserted
        : matches
        ? 'Linked content'
        : '';
    final lines = text.split('\n');
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) {
        if (start != null) return _preview(line.toString(), start, end!);
        line.clear();
      }
      final piece = lines[i];
      if (piece.isEmpty) continue;
      if (matches && (end == null || end == line.length)) {
        start ??= line.length;
        end = line.length + piece.length;
      }
      line.write(piece);
    }
  }
  return start == null ? null : _preview(line.toString(), start, end!);
}

BacklinkPreview? _backlinkPreview(Note note, String target) {
  for (final block in note.blocks) {
    final line = _linkedLine(block.delta, target);
    if (line != null) {
      if (block.login != null || block.details != null) {
        return (before: '', label: 'Linked content', after: '');
      }
      return line;
    }
    final table = block.table;
    if (table == null) continue;
    for (final cell in table.rows.expand((row) => row)) {
      final line = _linkedLine(cell.delta, target);
      if (line != null) return line;
    }
  }
  return null;
}

List<NoteBacklink> noteBacklinks(Iterable<Note> notes, String target) =>
    [
      for (final note in notes)
        if (note.id != target &&
            !note.isLocked &&
            !note.isDeleted &&
            !note.isPurged)
          if (_backlinkPreview(note, target) case final preview?)
            NoteBacklink(note, preview),
    ]..sort((a, b) {
      final recency = b.note.updatedAt.compareTo(a.note.updatedAt);
      return recency == 0 ? a.note.id.compareTo(b.note.id) : recency;
    });
