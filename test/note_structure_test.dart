import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_structure.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';

void main() {
  List<NoteBlock> example() => [
    NoteBlock.text('Example', kind: BlockKind.numbered),
    NoteBlock.text('Sub-example', kind: BlockKind.bullet, depth: 1),
    NoteBlock.text('Hello World', depth: 2),
    NoteBlock.text('Example 2', kind: BlockKind.numbered),
    NoteBlock.text('Example text area', depth: 1),
  ];
  test('numbering skips descendants and Markdown retains nested text/list structure', () {
    final b = example();
    expect(blockNumber(b, 0), 1);
    expect(blockNumber(b, 3), 2);
    final restored = Note.fromJson(Note(blocks: b).toJson());
    expect(restored.blocks.map((b) => b.depth), [0, 1, 2, 0, 1]);
    final markdown = noteMarkdown(restored);
    expect(
      markdown,
      contains(
        '1. Example\n\n    - Sub-example\n\n        Hello World\n\n2. Example 2\n\n    Example text area',
      ),
    );
    final legacy = Map<String, dynamic>.from(b[0].toJson())..remove('depth');
    expect(NoteBlock.fromJson(legacy).depth, 0);
  });
  test(
    'nested numbering restarts under each parent and resumes after descendants',
    () {
      final b = [
        NoteBlock.text('A', kind: BlockKind.numbered),
        NoteBlock.text('a', kind: BlockKind.numbered, depth: 1),
        NoteBlock.text('detail', depth: 2),
        NoteBlock.text('b', kind: BlockKind.numbered, depth: 1),
        NoteBlock.text('B', kind: BlockKind.numbered),
        NoteBlock.text('a again', kind: BlockKind.numbered, depth: 1),
      ];
      expect(
        [
          for (final i in [0, 1, 3, 4, 5]) blockNumber(b, i),
        ],
        [1, 1, 2, 2, 1],
      );
    },
  );
  test('moving and indenting a parent keep its descendants together', () {
    final b = example();
    final moved = moveSubtree(b, 0, 4);
    expect(moved.map((b) => b.text), [
      'Example 2',
      'Example text area',
      'Example',
      'Sub-example',
      'Hello World',
    ]);
    expect(changeDepth(b, 3, 1).map((b) => b.depth), [0, 1, 2, 1, 2]);
    expect(changeDepth(b, 1, -1).map((b) => b.depth), [0, 0, 1, 0, 1]);
    expect(identical(changeDepth(b, 0, 1), b), true);
  });
}
