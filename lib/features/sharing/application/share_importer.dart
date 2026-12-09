import '../../notes/application/notes_controller.dart';
import '../../notes/domain/note.dart';
import '../data/share_inbox.dart';
import '../domain/shared_text.dart';

class ShareImporter {
  final NotesController notes;
  final ShareInbox inbox;
  const ShareImporter(this.notes, this.inbox);

  /// Only the captured, ready workspace can claim a receipt. A failed local
  /// write/ack leaves the native receipt intact; its stable note ID makes retry
  /// safe even after a process restart or guest-to-Google migration.
  Future<Note?> import(SharedText receipt, bool Function() ready) async {
    final owner = notes.owner;
    bool current() => ready() && notes.owner == owner;
    if (!current()) return null;
    var note = notes.notes.where((n) => n.id == receipt.noteId).firstOrNull;
    if (note == null) {
      final claimed = await inbox.claim(receipt.id, owner);
      if (!current() || claimed.owner != owner) return null;
      note = claimed.toNote().copyWith(color: notes.creationColor);
      await notes.put(note, markEdited: false);
    } else {
      // A previous write may have failed after updating memory, or the process
      // may have stopped between a successful disk write and acknowledgement.
      await notes.persist();
      if (current()) notes.onLocalChange?.call();
    }
    await inbox.acknowledge(receipt.id);
    return current() && !note.isDeleted && !note.isPurged ? note : null;
  }
}
