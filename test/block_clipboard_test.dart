import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:scribefold/features/notes/application/block_clipboard.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/login_details.dart';
import 'package:scribefold/features/notes/domain/note.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  setUp(() async {
    container = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(MemoryLocalStore())],
    );
    await container.read(notesProvider.notifier).load();
  });
  tearDown(() => container.dispose());

  test('typed copy snapshots rich text, checklist state and credentials with new IDs', () {
    final source = [
      NoteBlock(
        kind: BlockKind.checklist,
        depth: 2,
        checked: true,
        gapAfter: 24,
        delta: [
          {
            'insert': 'Keep ',
            'attributes': {'bold': true},
          },
          {
            'insert': 'this',
            'attributes': {
              'link': 'https://example.test',
              'background': '#ff0000',
            },
          },
          {'insert': '\n'},
        ],
      ),
      NoteBlock(
        kind: BlockKind.login,
        depth: 3,
        login: const LoginDetails(
          platform: 'Steam',
          account: 'player',
          password: '  sample secret  ',
        ),
      ),
    ];
    container.read(blockClipboardProvider.notifier).copy('guest', source);
    final copy = container.read(blockClipboardProvider)!;
    final first = copy.instantiate(1), second = copy.instantiate(1);
    expect(first.map((b) => b.depth), [1, 2]);
    for (var i = 0; i < source.length; i++) {
      expect({
        ...first[i].toJson(),
        'id': source[i].id,
        'depth': source[i].depth,
      }, source[i].toJson());
      expect(first[i].id, isNot(source[i].id));
      expect(first[i].id, isNot(second[i].id));
    }
    // Mutable Delta edits after copying cannot alter the saved snapshot.
    source.first.delta.first['insert'] = 'Changed ';
    expect(copy.instantiate(0).first.text, 'Keep this');
    expect(first.last.login!.password, '  sample secret  ');
  });

  test('paste at maximum depth keeps subtree nesting intact', () {
    final blocks = [
      NoteBlock.text('Parent', depth: 1),
      NoteBlock.text('Child', depth: 3),
    ];
    container.read(blockClipboardProvider.notifier).copy('guest', blocks);
    expect(
      container
          .read(blockClipboardProvider)!
          .instantiate(6)
          .map((b) => b.depth),
      [4, 6],
    );
  });

  test(
    'typed clipboard clears on account change and cannot resurrect on return',
    () async {
      container.read(blockClipboardProvider.notifier).copy('guest', [
        NoteBlock.text('Private'),
      ]);
      expect(container.read(blockClipboardProvider), isNotNull);
      await container.read(notesProvider.notifier).load('other');
      expect(container.read(blockClipboardProvider), isNull);
      await container.read(notesProvider.notifier).load();
      expect(container.read(blockClipboardProvider), isNull);
    },
  );
}
