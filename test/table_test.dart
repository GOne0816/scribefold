import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_table.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/application/sync_engine.dart';
import 'package:scribefold/features/history/domain/note_revision.dart';

import 'sync_test.dart' show MemoryCloud;

NoteTable sampleTable() => NoteTable(
  rows: [
    [
      NoteTableCell(
        delta: [
          {'insert': 'Item\n'},
        ],
      ),
      NoteTableCell(
        delta: [
          {'insert': 'Cost\n'},
        ],
      ),
    ],
    [
      NoteTableCell(
        delta: [
          {
            'insert': 'Coffee',
            'attributes': {'bold': true},
          },
          {'insert': '\nBeans | milk\n'},
        ],
      ),
      NoteTableCell(
        delta: [
          {'insert': '250'},
          {
            'insert': '\n',
            'attributes': {'align': 'right'},
          },
        ],
      ),
    ],
  ],
);

void main() {
  test('rich table survives portable JSON, search, clipboard and history without becoming empty', () {
    final table = sampleTable();
    final block = NoteBlock(kind: BlockKind.table, table: table);
    final note = Note(blocks: [block]);
    final decoded = Note.fromJson(
      jsonDecode(jsonEncode(note.toJson())) as Map<String, dynamic>,
    );
    expect(decoded.blocks.single.table!.toJson(), table.toJson());
    expect(
      decoded.blocks.single.table!.rows[1][0].text,
      'Coffee\nBeans | milk',
    );
    expect(decoded.blocks.single.table!.rows[1][1].alignment, 'right');
    expect(note.isEmpty, false);
    expect(note.matches('Coffee milk'), true);
    expect(note.preview, contains('250'));
    expect(Note(blocks: [NoteBlock(kind: BlockKind.table)]).isEmpty, true);
    final revision = NoteRevision.capture(
      note,
      note.updatedAt + 1,
      RevisionReason.automatic,
    );
    expect(
      revision.applyTo(note).blocks.single.table!.toJson(),
      table.toJson(),
    );
    final pasted = BlockCopy(
      'guest',
      jsonEncode([block.toJson()]),
    ).instantiate(1).single;
    expect(pasted.id, isNot(block.id));
    expect(pasted.depth, 1);
    expect(pasted.table!.toJson(), table.toJson());
    expect(
      block.copyWith(kind: BlockKind.paragraph).toJson().containsKey('table'),
      false,
    );
  });

  test('row and column edits preserve surrounding rich cells and enforce rectangular bounds', () {
    final initial = sampleTable();
    final modified = initial.insertRow(1).insertColumn(0);
    expect(modified.rowCount, 3);
    expect(modified.columnCount, 3);
    expect(modified.rows[2][1].id, initial.rows[1][0].id);
    expect(modified.rows[2][1].delta, initial.rows[1][0].delta);
    expect(modified.removeRow(1).removeColumn(0).toJson(), initial.toJson());
    final one = NoteTable(
      rows: [
        [NoteTableCell()],
      ],
    );
    expect(one.removeRow(0), same(one));
    expect(one.removeColumn(0), same(one));
    var largest = one;
    for (var r = 1; r < NoteTable.maxRows; r++) {
      largest = largest.insertRow(r);
    }
    for (var c = 1; c < NoteTable.maxColumns; c++) {
      largest = largest.insertColumn(c);
    }
    expect(largest.insertRow(0), same(largest));
    expect(largest.insertColumn(0), same(largest));
    expect(() => NoteTable(rows: []), throwsFormatException);
    expect(
      () => NoteTable(
        rows: [
          [NoteTableCell()],
          [],
        ],
      ),
      throwsFormatException,
    );
    final duplicate = NoteTableCell();
    expect(
      () => NoteTable(
        rows: [
          [duplicate, duplicate],
        ],
      ),
      throwsFormatException,
    );
    expect(
      () => NoteTableCell.fromJson({
        'id': 'x',
        'delta': [
          {'insert': 'no newline'},
        ],
      }),
      throwsFormatException,
    );
    expect(
      () => NoteTableCell.fromJson({
        'id': 'x',
        'delta': [
          {
            'insert': {'image': 'x'},
          },
        ],
      }),
      throwsFormatException,
    );
  });

  test('Markdown export preserves rich multiline cells, alignment and an optional header', () {
    final table = sampleTable();
    final markdown = noteMarkdown(
      Note(
        title: 'Budget',
        blocks: [NoteBlock(kind: BlockKind.table, table: table)],
      ),
    );
    expect(markdown, contains('<th align="left">Item</th>'));
    expect(
      markdown,
      contains('<td align="left"><strong>Coffee</strong><br>Beans | milk</td>'),
    );
    expect(markdown, contains('<td align="right">250</td>'));
    expect(tableMarkdown(table.toggleHeader()), isNot(contains('<th')));
    final escaped = NoteTable(
      rows: [
        [
          NoteTableCell(
            delta: [
              {'insert': '<test> & "value"\n'},
            ],
          ),
        ],
      ],
    );
    expect(
      tableMarkdown(escaped),
      contains('&lt;test&gt; &amp; &quot;value&quot;'),
    );
  });

  test('offline table edit persists through restart, upload and a second device restore', () async {
    final directory = await Directory.systemTemp.createTemp('nexa-table');
    final cloud = MemoryCloud();
    SyncEngine? engine;
    try {
      final first = NotesController(LocalStore(directory));
      await first.load('user');
      engine = SyncEngine(first, cloud, (_, _) {})..start();
      engine.connectivity(false);
      final note = Note(
        title: 'Budget',
        blocks: [NoteBlock(kind: BlockKind.table, table: sampleTable())],
      );
      await first.put(note);
      await engine.flush();
      expect(cloud.docs, isEmpty);
      final restored = NotesController(LocalStore(directory));
      await restored.load('user');
      expect(
        restored.notes.single.blocks.single.table!.rows[1][0].text,
        contains('Coffee'),
      );
      expect(restored.pending, contains(note.id));
      engine.connectivity(true);
      await engine.flush();
      final remote = Note.fromJson(
        jsonDecode(jsonEncode(cloud.docs[note.id]!.toJson()))
            as Map<String, dynamic>,
      );
      final second = NotesController(
        LocalStore(Directory('${directory.path}/second')),
      );
      await second.load('user');
      await second.merge([remote]);
      expect(
        second.notes.single.blocks.single.table!.toJson(),
        sampleTableShape(note),
      );
      expect(first.pending, isEmpty);
    } finally {
      await engine?.close();
      await cloud.stream.close();
      await directory.delete(recursive: true);
    }
  });
}

Map<String, dynamic> sampleTableShape(Note note) =>
    note.blocks.single.table!.toJson();
