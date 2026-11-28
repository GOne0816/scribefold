import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/domain/block_merge.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_structure.dart';

void main() {
  for (final kind in [
    BlockKind.paragraph,
    BlockKind.quote,
    BlockKind.callout,
    BlockKind.code,
    BlockKind.heading1,
    BlockKind.heading2,
    BlockKind.heading3,
    BlockKind.bullet,
    BlockKind.numbered,
    BlockKind.checklist,
  ]) {
    test(
      '$kind merges rich text without changing IDs, order or whitespace',
      () {
        final upper = NoteBlock(
          kind: kind,
          gapAfter: 12,
          delta: [
            {
              'insert': '  First 😀',
              'attributes': {'bold': true},
            },
            {'insert': '\n\n'},
          ],
        );
        final lower = NoteBlock(
          kind: kind,
          gapAfter: 36,
          delta: [
            {
              'insert': 'Second',
              'attributes': {'italic': true, 'link': 'https://example.com'},
            },
            {'insert': '\n'},
          ],
        );
        final other = NoteBlock.text('Untouched');
        final blocks = [upper, lower, other];
        final merged = mergeBlocks(blocks, 0);
        expect(merged.length, 2);
        expect(merged.first.id, upper.id);
        expect(merged.first.kind, kind);
        expect(merged.first.copyText, '  First 😀\n\nSecond');
        expect(merged.first.delta, [...upper.delta, ...lower.delta]);
        expect(merged.first.gapAfter, 36);
        expect(merged.last, same(other));
        expect(blocks, [upper, lower, other]);
      },
    );
  }

  test(
    'mixed text keeps upper container and children/numbering stay coherent',
    () {
      final blocks = [
        NoteBlock.text('First', kind: BlockKind.numbered),
        NoteBlock.text('Continued', kind: BlockKind.paragraph),
        NoteBlock.text('Nested detail', depth: 1),
        NoteBlock.text('Second item', kind: BlockKind.numbered),
      ];
      final merged = mergeBlocks(blocks, 0);
      expect(merged.map((b) => b.copyText), [
        'First\nContinued',
        'Nested detail',
        'Second item',
      ]);
      expect(merged.map((b) => b.depth), [0, 1, 0]);
      expect(blockNumber(merged, 2), 2);
    },
  );

  test(
    'structural boundaries and completed tasks cannot silently lose meaning',
    () {
      for (final kind in [
        BlockKind.image,
        BlockKind.table,
        BlockKind.login,
        BlockKind.divider,
      ]) {
        final blocks = [NoteBlock(kind: kind), NoteBlock.text('Keep')];
        expect(canMergeBlocks(blocks, 0), false);
        expect(mergeBlocks(blocks, 0), same(blocks));
        expect(canMergeBlocks(blocks.reversed.toList(), 0), false);
      }
      expect(
        canMergeBlocks([
          NoteBlock.text('Parent'),
          NoteBlock.text('Child', depth: 1),
        ], 0),
        false,
      );
      expect(
        canMergeBlocks([
          NoteBlock.text('Done', kind: BlockKind.checklist, checked: true),
          NoteBlock.text('Todo', kind: BlockKind.checklist),
        ], 0),
        false,
      );
      expect(
        canMergeBlocks([
          NoteBlock.text('Todo', kind: BlockKind.checklist),
          NoteBlock.text('Plain'),
        ], 0),
        false,
      );
      expect(canMergeBlocks([], -1), false);
      expect(canMergeBlocks([NoteBlock()], 0), false);
    },
  );
}
