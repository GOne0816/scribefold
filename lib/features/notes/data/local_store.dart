import 'dart:convert';
import 'dart:io';

import '../domain/note.dart';
import '../domain/note_template.dart';
import '../../images/data/image_files.dart';

class LocalSnapshot {
  final List<Note> notes;
  final Set<String> pending;
  LocalSnapshot(this.notes, this.pending);
}

/// Serialized, atomic replacement prevents an earlier save from overtaking a later one.
class LocalStore {
  final Directory directory;
  Future<void> _writes = Future.value();
  LocalStore(this.directory);
  late final images = ImageFiles(directory);
  File _file(String owner) =>
      File('${directory.path}/notes_${Uri.encodeComponent(owner)}.json');
  Future<LocalSnapshot> read(String owner) async {
    await _writes;
    final file = _file(owner);
    if (!await file.exists()) return LocalSnapshot([], {});
    final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    return LocalSnapshot(
      (json['notes'] as List)
          .map((n) => Note.fromJson(Map<String, dynamic>.from(n as Map)))
          .toList(),
      Set<String>.from(json['pending'] as List? ?? []),
    );
  }

  Future<void> write(String owner, Iterable<Note> notes, Set<String> pending) {
    final payload = jsonEncode({
      'version': 1,
      'notes': notes.map((n) => n.toJson()).toList(),
      'pending': pending.toList(),
    });
    final operation = _writes.catchError((Object _) {}).then((_) async {
      await directory.create(recursive: true);
      final file = _file(owner);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(payload, flush: true);
      await temp.rename(file.path);
    });
    _writes = operation;
    return operation;
  }

  Future<void> flush() => _writes;

  File _templatesFile(String owner) =>
      File('${directory.path}/templates_${Uri.encodeComponent(owner)}.json');
  Future<List<NoteTemplate>> readTemplates(String owner) async {
    // A failed mutation must not hide the last successfully saved library.
    await _writes.catchError((Object _) {});
    return _readTemplates(owner);
  }

  Future<List<NoteTemplate>> _readTemplates(String owner) async {
    final file = _templatesFile(owner);
    if (!await file.exists()) return [];
    return [
      for (final j in jsonDecode(await file.readAsString()) as List)
        NoteTemplate.fromJson(Map<String, dynamic>.from(j as Map)),
    ];
  }

  /// Read/modify/replace inside the same queue as note writes: no lost updates.
  Future<void> updateTemplates(
    String owner,
    void Function(List<NoteTemplate>) change,
  ) {
    final operation = _writes.catchError((Object _) {}).then((_) async {
      final items = await _readTemplates(owner);
      change(items);
      await directory.create(recursive: true);
      final file = _templatesFile(owner),
          temp = File('${_templatesFile(owner).path}.tmp');
      await temp.writeAsString(
        jsonEncode([for (final item in items) item.toJson()]),
        flush: true,
      );
      await temp.rename(file.path);
    });
    _writes = operation;
    return operation;
  }

  File _historyFile(String owner) =>
      File('${directory.path}/history_${Uri.encodeComponent(owner)}.json');
  Future<String?> readHistory(String owner) async {
    await _writes;
    final file = _historyFile(owner);
    return await file.exists() ? await file.readAsString() : null;
  }

  Future<void> writeHistory(String owner, String payload) {
    final operation = _writes.catchError((Object _) {}).then((_) async {
      await directory.create(recursive: true);
      final file = _historyFile(owner),
          temp = File('${_historyFile(owner).path}.tmp');
      await temp.writeAsString(payload, flush: true);
      await temp.rename(file.path);
    });
    _writes = operation;
    return operation;
  }
}
