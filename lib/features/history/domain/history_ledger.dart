import 'dart:convert';

import '../../notes/domain/note.dart';
import 'note_revision.dart';

/// Mutable only inside NotesController; persisted independently of hot note writes.
class HistoryLedger {
  static const limit = 30;
  final Map<String, List<NoteRevision>> entries;
  final Set<String> pending, purges, cleaned;
  String? _encoded;
  HistoryLedger({
    Map<String, List<NoteRevision>>? entries,
    Set<String>? pending,
    Set<String>? purges,
    Set<String>? cleaned,
  }) : entries = entries ?? {},
       pending = pending ?? {},
       purges = purges ?? {},
       cleaned = cleaned ?? {};
  static String key(NoteRevision r) => '${r.noteId}/${r.id}';
  void changed() => _encoded = null;
  List<NoteRevision> versions(String noteId) => [...?entries[noteId]]
    ..sort(
      (a, b) => b.capturedAt != a.capturedAt
          ? b.capturedAt.compareTo(a.capturedAt)
          : b.id.compareTo(a.id),
    );
  List<NoteRevision> get waiting =>
      entries.values
          .expand((e) => e)
          .where((r) => pending.contains(key(r)))
          .toList()
        ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));
  void record(Note note, int now, RevisionReason reason) {
    if (note.isLocked ||
        note.isPurged ||
        (note.isEmpty && reason != RevisionReason.beforeRestore)) {
      return;
    }
    final r = NoteRevision.capture(note, now, reason);
    final list = entries.putIfAbsent(note.id, () => []);
    if (list.any((e) => e.id == r.id)) return;
    list.add(r);
    pending.add(key(r));
    _trim(note.id);
    changed();
  }

  void _trim(String noteId) {
    final ordered = versions(noteId);
    entries[noteId] = ordered
        .where((r) => ordered.indexOf(r) < limit || pending.contains(key(r)))
        .toList();
  }

  void acknowledge(NoteRevision revision) {
    pending.remove(key(revision));
    _trim(revision.noteId);
    changed();
  }

  bool _discardVersions(String noteId) {
    final removed = entries.remove(noteId) != null;
    final pendingCount = pending.length;
    pending.removeWhere((id) => id.startsWith('$noteId/'));
    return removed || pendingCount != pending.length;
  }

  bool forgetProtected(String noteId) {
    final discarded = _discardVersions(noteId);
    final removedPurge = purges.remove(noteId);
    if (discarded || removedPurge) changed();
    return discarded || removedPurge;
  }

  bool purge(String noteId) {
    final discarded = _discardVersions(noteId);
    final queued = !cleaned.contains(noteId) && purges.add(noteId);
    if (discarded || queued) changed();
    return discarded || queued;
  }

  void acknowledgePurge(String noteId) {
    purges.remove(noteId);
    cleaned.add(noteId);
    changed();
  }

  void merge(
    String noteId,
    Iterable<NoteRevision> remote, {
    bool authoritative = false,
  }) {
    final local = versions(noteId);
    final map = {
      for (final r in local)
        if (!authoritative || pending.contains(key(r))) r.id: r,
    };
    for (final r in remote) {
      if (r.noteId != noteId || pending.contains(key(r))) continue;
      map[r.id] = r;
    }
    entries[noteId] = map.values.toList();
    _trim(noteId);
    changed();
  }

  void importGuest(HistoryLedger guest) {
    for (final list in guest.entries.values) {
      for (final r in list) {
        final own = entries.putIfAbsent(r.noteId, () => []);
        if (!own.any((e) => e.id == r.id)) own.add(r);
        pending.add(key(r));
      }
    }
    purges.addAll(guest.purges);
    cleaned.addAll(guest.cleaned);
    for (final id in entries.keys.toList()) {
      _trim(id);
    }
    changed();
  }

  String encode() => _encoded ??= jsonEncode({
    'version': 1,
    'revisions': entries.values
        .expand((e) => e)
        .map((r) => r.toJson())
        .toList(),
    'pending': pending.toList(),
    'purges': purges.toList(),
    'cleaned': cleaned.toList(),
  });
  factory HistoryLedger.decode(String? value) {
    if (value == null) return HistoryLedger();
    final data = jsonDecode(value) as Map<String, dynamic>;
    final ledger = HistoryLedger(
      pending: Set<String>.from(data['pending'] as List? ?? []),
      purges: Set<String>.from(data['purges'] as List? ?? []),
      cleaned: Set<String>.from(data['cleaned'] as List? ?? []),
    );
    for (final raw in data['revisions'] as List? ?? []) {
      final r = NoteRevision.fromJson(Map<String, dynamic>.from(raw as Map));
      ledger.entries.putIfAbsent(r.noteId, () => []).add(r);
    }
    return ledger;
  }
}
