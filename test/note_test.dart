import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/data/local_store.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';

void main() {
  test('empty drafts ignore whitespace and formatting scaffolds but preserve written and embedded content', () {
    expect(Note().isEmpty, true);
    expect(
      Note(
        title: '  \n',
        blocks: [
          NoteBlock.text('  ', kind: BlockKind.code),
          NoteBlock(kind: BlockKind.divider),
        ],
      ).isEmpty,
      true,
    );
    expect(Note(title: 'Title only').isEmpty, false);
    expect(Note(blocks: [NoteBlock.text('Only body')]).isEmpty, false);
    expect(
      Note(
        blocks: [
          NoteBlock(
            delta: [
              {
                'insert': {'image': 'local-image'},
              },
              {'insert': '\n'},
            ],
          ),
        ],
      ).isEmpty,
      false,
    );
  });

  test('Markdown export keeps formatted text, links and checklist state', () {
    final note = Note(
      title: 'Export',
      labels: ['work'],
      blocks: [
        NoteBlock(
          delta: [
            {
              'insert': 'Hello ',
              'attributes': {'bold': true},
            },
            {
              'insert': 'world',
              'attributes': {'link': 'https://example.com'},
            },
            {'insert': '\n'},
          ],
        ),
        NoteBlock.text('Done', kind: BlockKind.checklist, checked: true),
        NoteBlock.text('print(42);', kind: BlockKind.code),
      ],
    );
    final md = noteMarkdown(note);
    expect(md, contains('**Hello** [world](https://example.com)'));
    expect(md, contains('- [x] Done'));
    expect(md, contains('```\nprint(42);\n```'));
    expect(md, contains('#work'));
  });
  test(
    'a purge advances beyond a newer stale restore for server reconciliation',
    () {
      final purged = Note(
        blocks: [],
        isDeleted: true,
        isPurged: true,
        updatedAt: 100,
      );
      final staleRestore = purged.copyWith(
        isDeleted: false,
        isPurged: false,
        title: 'Restored',
        updatedAt: 200,
      );
      final winner = newest(purged, staleRestore);
      expect(winner.isPurged, true);
      expect(winner.updatedAt, 201);
      expect(newest(staleRestore, purged).updatedAt, 201);
    },
  );
  test('two tombstones converge on the newer timestamp', () {
    final a = Note(
      title: '',
      blocks: [],
      isDeleted: true,
      isPurged: true,
      updatedAt: 100,
    );
    final b = a.copyWith(updatedAt: 200);
    expect(newest(a, b).updatedAt, 200);
    expect(newest(b, a).updatedAt, 200);
  });
  test(
    'equal timestamp conflicts resolve identically in either arrival order',
    () {
      final a = Note(title: 'A', updatedAt: 100);
      final b = a.copyWith(title: 'B');
      expect(newest(a, b).title, newest(b, a).title);
    },
  );

  test('notes and pending outbox survive a restart', () async {
    final dir = await Directory.systemTemp.createTemp('nexa-test');
    try {
      final first = NotesController(LocalStore(dir));
      await first.load();
      final note = Note(
        title: 'An idea',
        blocks: [NoteBlock.text('Offline first')],
      );
      await first.put(note);
      final restored = NotesController(LocalStore(dir));
      await restored.load();
      expect(restored.state.single.title, 'An idea');
      expect(restored.pending, contains(note.id));
      expect(restored.state.single.preview, 'Offline first');
    } finally {
      await dir.delete(recursive: true);
    }
  });
  test('JSON roundtrip and timestamp conflict resolution', () {
    final note = Note(title: 'Old', updatedAt: 100);
    final updated = note.copyWith(title: 'New', updatedAt: 200);
    expect(Note.fromJson(updated.toJson()).title, 'New');
    expect(newest(updated, note).title, 'New');
    expect(newest(note, updated).title, 'New');
  });
}
