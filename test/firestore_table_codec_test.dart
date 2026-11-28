import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/data/firestore_note_codec.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';

void main() {
  late Map<String, dynamic> wire;
  setUp(() {
    wire = jsonDecode(
      File('test/fixtures/firestore-table-note.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test(
    'Android SDK fixture equals the actual upload codec and retains rich cells',
    () {
      final note = Note.fromJson(wire);
      expect(firestoreNoteData(note), wire);
      expect(note.blocks.single.table!.rows[0][0].delta.first['attributes'], {
        'bold': true,
      });
      expect(note.blocks.single.table!.rows[1][1].text, '250');
      // Local JSON stays on its existing shape; uploading must not mutate it.
      final local = note.toJson();
      expect(local['blocks'][0]['table']['rows'][0], isA<List>());
      firestoreNoteData(note);
      expect(note.toJson(), local);
    },
  );

  test('old row lists and cloud row maps preserve fingerprints and retained history', () {
    final restored = Note.fromJson(wire);
    final local = Note.fromJson(
      jsonDecode(jsonEncode(restored.toJson())) as Map<String, dynamic>,
    );
    expect(restored.toJson(), local.toJson());
    expect(contentFingerprint(restored), contentFingerprint(local));
    final version = NoteRevision.capture(local, 2000, RevisionReason.automatic);
    final retained = NoteRevision.fromJson(
      jsonDecode(jsonEncode(version.toJson())) as Map<String, dynamic>,
    );
    expect(retained.applyTo(restored).toJson(), restored.toJson());
    expect(firestoreNoteData(retained.applyTo(restored)), wire);
  });

  test('ordinary notes are unchanged and multiple large tables have no nested arrays', () {
    final ordinary = Note(blocks: [NoteBlock.text('paragraph')]);
    expect(firestoreNoteData(ordinary), ordinary.toJson());
    final table = NoteTable(
      rows: List.generate(
        50,
        (r) => List.generate(
          12,
          (c) => NoteTableCell(
            delta: [
              {'insert': '$r,$c\n'},
            ],
          ),
        ),
      ),
    );
    final note = Note(
      blocks: [
        NoteBlock(kind: BlockKind.table, table: table),
        NoteBlock.text('between'),
        NoteBlock(kind: BlockKind.table),
      ],
    );
    void validate(dynamic value) {
      if (value is List) {
        for (final item in value) {
          expect(
            item,
            isNot(isA<List>()),
            reason: 'Firestore array elements cannot be arrays',
          );
          validate(item);
        }
      } else if (value is Map) {
        value.values.forEach(validate);
      }
    }

    final uploaded = firestoreNoteData(note);
    validate(uploaded);
    expect(Note.fromJson(uploaded).toJson(), note.toJson());
  });

  test(
    'malformed cloud row wrappers fail instead of silently losing cells',
    () {
      for (final row in [
        <String, dynamic>{},
        {'cells': 'bad'},
        {
          'cells': [null],
        },
      ]) {
        expect(
          () => NoteTable.fromJson({
            'hasHeader': true,
            'rows': [row],
          }),
          throwsA(anyOf(isA<FormatException>(), isA<TypeError>())),
        );
      }
    },
  );
}
