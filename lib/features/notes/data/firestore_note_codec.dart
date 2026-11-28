import '../domain/note.dart';

/// Firestore rejects an array directly inside another array. Keep portable
/// note/history/encryption JSON unchanged, and wrap table rows only on upload.
/// NoteTable reads both this wire shape and the original local row lists.
Map<String, dynamic> firestoreNoteData(Note note) {
  final data = note.toJson();
  data['blocks'] = [
    for (final raw in data['blocks'] as List)
      if (raw['kind'] == BlockKind.table.name)
        {
          ...raw as Map<String, dynamic>,
          'table': {
            ...raw['table'] as Map<String, dynamic>,
            'rows': [
              for (final row in raw['table']['rows'] as List) {'cells': row},
            ],
          },
        }
      else
        raw,
  ];
  return data;
}
