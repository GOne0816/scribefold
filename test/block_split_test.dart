import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/application/block_split.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/note_structure.dart';

void main() {
  for (final kind in [
    BlockKind.paragraph,
    BlockKind.heading1,
    BlockKind.heading2,
    BlockKind.heading3,
    BlockKind.quote,
    BlockKind.callout,
    BlockKind.code,
    BlockKind.bullet,
    BlockKind.numbered,
    BlockKind.checklist,
  ]) {
    test(
      '$kind splits rich text while preserving type, state and trailing space',
      () {
        final source = NoteBlock(
          kind: kind,
          depth: 1,
          checked: true,
          gapAfter: 36,
          delta: [
            {
              'insert': 'Alpha 😀',
              'attributes': {'bold': true},
            },
            {
              'insert': 'Beta  ',
              'attributes': {'italic': true, 'code': true},
            },
            {'insert': '\n'},
          ],
        );
        final original = source.toJson();
        final other = NoteBlock.text('Keep');
        final split = splitBlock([source, other], 0, 8)!;
        expect(split.blocks.length, 3);
        expect(split.blocks.first.id, source.id);
        expect(split.blocks[1].id, split.nextId);
        expect(split.nextId, isNot(source.id));
        expect(split.blocks.take(2).map((b) => b.kind), [kind, kind]);
        expect(split.blocks.take(2).map((b) => b.checked), [true, true]);
        expect(split.blocks.take(2).map((b) => b.depth), [1, 1]);
        expect(split.blocks.take(2).map((b) => b.gapAfter), [0, 36]);
        expect(split.blocks.take(2).map((b) => b.copyText), [
          'Alpha 😀',
          'Beta  ',
        ]);
        expect(split.blocks.first.delta.first['attributes'], {'bold': true});
        expect(split.blocks[1].delta.first['attributes'], {
          'italic': true,
          'code': true,
        });
        expect(split.blocks.last, same(other));
        expect(source.toJson(), original);
      },
    );
  }

  test(
    'an existing newline becomes the boundary without adding blank lines',
    () {
      for (final offset in [3, 4]) {
        final source = NoteBlock.text('One\nTwo', kind: BlockKind.code);
        final split = splitBlock([source], 0, offset)!;
        expect(split.blocks.map((b) => b.copyText), ['One', 'Two']);
      }
      final source = NoteBlock.text('One\n\nTwo');
      for (final offset in [3, 4]) {
        expect(splitBlock([source], 0, offset)!.blocks.map((b) => b.copyText), [
          'One',
          '\nTwo',
        ]);
      }
    },
  );

  test(
    'children keep their parent and numbered siblings remain consistent',
    () {
      final source = NoteBlock.text(
        'FirstSecond',
        kind: BlockKind.numbered,
        gapAfter: 12,
      );
      final child = NoteBlock.text('Child', depth: 1);
      final last = NoteBlock.text('Last', kind: BlockKind.numbered);
      final split = splitBlock([source, child, last], 0, 5)!;
      expect(split.blocks.map((b) => b.copyText), [
        'First',
        'Child',
        'Second',
        'Last',
      ]);
      expect(split.blocks[1], same(child));
      expect(split.blocks.first.gapAfter, 12);
      expect(split.blocks[2].gapAfter, 0);
      expect(
        [
          for (final i in [0, 2, 3]) blockNumber(split.blocks, i),
        ],
        [1, 2, 3],
      );
    },
  );

  test(
    'edges, non-text blocks and positions inside UTF-16 pairs are rejected',
    () {
      final text = NoteBlock.text('A😀B');
      expect(canSplitBlock(text, 0), false);
      expect(canSplitBlock(text, 4), false);
      expect(canSplitBlock(text, 2), false);
      expect(canSplitBlock(text, 3), true);
      expect(splitBlock([], 0, 1), null);
      expect(splitBlock([text], -1, 1), null);
      for (final kind in [
        BlockKind.table,
        BlockKind.image,
        BlockKind.login,
        BlockKind.divider,
      ]) {
        expect(
          canSplitBlock(
            NoteBlock(
              kind: kind,
              delta: [
                {'insert': 'AB\n'},
              ],
            ),
            1,
          ),
          false,
        );
      }
    },
  );
}
