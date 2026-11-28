import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../notes/domain/note.dart';

enum RevisionReason { automatic, beforeRestore, remote }

dynamic _ordered(dynamic value) {
  if (value is Map) {
    final keys = value.keys.cast<String>().toList()..sort();
    return {for (final key in keys) key: _ordered(value[key])};
  }
  return value is List ? value.map(_ordered).toList() : value;
}

Map<String, dynamic> noteContent(Note note) => {
  'title': note.title,
  'blocks': note.toJson()['blocks'],
  'labels': note.labels,
};

String contentFingerprint(Note note) => sha256
    .convert(
      utf8.encode(
        jsonEncode(
          _ordered({
            ...noteContent(note),
            'blocks': (note.toJson()['blocks'] as List)
                .map(
                  (b) => Map<String, dynamic>.from(b as Map)
                    ..remove('id')
                    ..remove('unlockProof'),
                )
                .toList(),
          }),
        ),
      ),
    )
    .toString();

/// Immutable, detached content. Layout/status metadata stays on the live note.
class NoteRevision {
  final String id, noteId, contentJson, contentHash;
  final int editedAt, capturedAt;
  final RevisionReason reason;
  const NoteRevision({
    required this.id,
    required this.noteId,
    required this.contentJson,
    required this.contentHash,
    required this.editedAt,
    required this.capturedAt,
    required this.reason,
  });

  factory NoteRevision.capture(Note note, int now, RevisionReason reason) {
    final hash = contentFingerprint(note);
    return NoteRevision(
      id: '${note.updatedAt}_${hash.substring(0, 24)}',
      noteId: note.id,
      contentJson: jsonEncode(noteContent(note)),
      contentHash: hash,
      editedAt: note.updatedAt,
      capturedAt: now < note.updatedAt ? note.updatedAt : now,
      reason: reason,
    );
  }

  Note applyTo(Note current) {
    final data = jsonDecode(contentJson) as Map<String, dynamic>;
    return Note.fromJson({...current.toJson(), ...data})
        .copyWith(unlockProof: current.unlockProof);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'noteId': noteId,
    'contentJson': contentJson,
    'contentHash': contentHash,
    'editedAt': editedAt,
    'capturedAt': capturedAt,
    'reason': reason.name,
  };

  factory NoteRevision.fromJson(Map<String, dynamic> json) {
    final id = json['id'],
        noteId = json['noteId'],
        payload = json['contentJson'],
        hash = json['contentHash'];
    final edited = json['editedAt'], captured = json['capturedAt'];
    if (id is! String ||
        noteId is! String ||
        payload is! String ||
        hash is! String ||
        edited is! int ||
        captured is! int ||
        edited < 0 ||
        captured < edited ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
        id != '${edited}_${hash.substring(0, 24)}') {
      throw const FormatException('Invalid note version.');
    }
    final data = jsonDecode(payload);
    if (data is! Map ||
        data['title'] is! String ||
        data['blocks'] is! List ||
        data['labels'] is! List ||
        (data['labels'] as List).any((l) => l is! String)) {
      throw const FormatException('Invalid version content.');
    }
    final protected =
        (data['blocks'] as List).length == 1 &&
        data['blocks'][0] is Map &&
        data['blocks'][0]['kind'] == 'encrypted';
    for (final block in protected ? const [] : data['blocks'] as List) {
      if (block is! Map ||
          block['delta'] is! List ||
          (block['delta'] as List).any(
            (op) =>
                op is! Map ||
                (op['insert'] is! String && op['insert'] is! Map) ||
                (op['attributes'] != null && op['attributes'] is! Map),
          )) {
        throw const FormatException('Invalid version block.');
      }
    }
    final revision = NoteRevision(
      id: id,
      noteId: noteId,
      contentJson: payload,
      contentHash: hash,
      editedAt: edited,
      capturedAt: captured,
      reason: RevisionReason.values.byName(json['reason'] as String),
    );
    if (contentFingerprint(revision.applyTo(Note(id: noteId))) != hash) {
      throw const FormatException('Version content is incomplete.');
    }
    return revision;
  }
}
