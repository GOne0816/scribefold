import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/data/markdown_export.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'fixed_time.dart';
import 'ui_test.dart' show MemoryLocalStore;

void main() {
  late ProviderContainer container;
  setUp(() async {
    SharedPreferences.setMockInitialValues({'welcomed': true});
    container = ProviderContainer(
      overrides: [
        localStoreProvider.overrideWithValue(MemoryLocalStore()),
        preferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    await container.read(notesProvider.notifier).load();
  });
  tearDown(() => container.dispose());

  q.QuillEditor field(WidgetTester tester, [int index = 0]) =>
      tester.widget<q.QuillEditor>(find.byType(q.QuillEditor).at(index));
  Future<void> focusEnd(WidgetTester tester, [int index = 0]) async {
    final editor = field(tester, index);
    editor.focusNode.requestFocus();
    editor.controller.updateSelection(
      TextSelection.collapsed(offset: editor.controller.document.length - 1),
      q.ChangeSource.local,
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, Note note) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await container.read(notesProvider.notifier).put(note);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const NexaApp()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
    await focusEnd(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
  }

  Future<void> input(WidgetTester tester, String text) async {
    final editor = tester
        .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
        .singleWhere((editor) => editor.focusNode.hasFocus);
    final controller = editor.controller;
    final range = controller.selection;
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: controller.document.toPlainText().replaceRange(
          range.start,
          range.end,
          text,
        ),
        selection: TextSelection.collapsed(offset: range.start + text.length),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> softBreak(WidgetTester tester) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await input(tester, '\n');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  }

  Note saved() => container.read(notesProvider).single;

  for (final kind in [
    BlockKind.paragraph,
    BlockKind.heading1,
    BlockKind.heading2,
    BlockKind.heading3,
    BlockKind.code,
    BlockKind.callout,
    BlockKind.quote,
  ]) {
    testWidgetsAtFixedTime(
      '${kind.name}: multiline Enter, deliberate blank lines, exit and Undo',
      (tester) async {
        final parent = NoteBlock(
          kind: kind,
          delta: [
            {
              'insert': 'Email: demo@example.test',
              'attributes': {'bold': true},
            },
            {'insert': '\n'},
          ],
        );
        final child = NoteBlock.text('Keep the child', depth: 1);
        final following = NoteBlock.text('Following paragraph');
        await open(
          tester,
          Note(
            title: 'Multiline ${kind.name}',
            blocks: [parent, child, following],
          ),
        );
        await input(tester, '\n');
        expect(saved().blocks.length, 3);
        expect(saved().blocks.first.id, parent.id);
        expect(saved().blocks.first.kind, kind);
        await input(tester, 'Password: sample-only');
        expect(
          saved().blocks.first.text,
          'Email: demo@example.test\nPassword: sample-only',
        );

        // Shift+Enter preserves intentional blank lines without an extra pill tool.
        await softBreak(tester);
        await softBreak(tester);
        await input(tester, 'One more detail');
        final content =
            'Email: demo@example.test\nPassword: sample-only\n\nOne more detail';
        expect(saved().blocks.length, 3);
        expect(saved().blocks.first.text, content);
        expect(saved().blocks.first.delta.first['attributes']['bold'], true);

        // Enter inside a block stays there even when a trailing empty line exists.
        await input(tester, '\n');
        field(tester).controller.updateSelection(
          const TextSelection.collapsed(offset: 7),
          q.ChangeSource.local,
        );
        await tester.pumpAndSettle();
        await input(tester, '\n');
        expect(saved().blocks.length, 3);
        expect(saved().blocks.first.kind, kind);
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        await focusEnd(tester);

        // The second Enter on the last empty line exits after the entire subtree.
        await input(tester, '\n');
        expect(saved().blocks.length, 4);
        expect(saved().blocks.map((b) => b.id).take(2), [parent.id, child.id]);
        expect(saved().blocks.last.id, following.id);
        expect(saved().blocks[2].kind, BlockKind.paragraph);
        expect(saved().blocks[2].depth, parent.depth);
        expect(saved().blocks.first.text, content);
        expect(
          Note.fromJson(saved().toJson()).blocks.first.delta,
          saved().blocks.first.delta,
        );
        await tester.tap(find.byTooltip('Undo'));
        await tester.pumpAndSettle();
        expect(saved().blocks.length, 3);
        expect(saved().blocks.first.kind, kind);
        expect(
          saved().blocks.first.delta.map((op) => op['insert']).join(),
          '$content\n\n',
        );
        await tester.tap(find.byTooltip('Redo'));
        await tester.pumpAndSettle();
        expect(saved().blocks.length, 4);
        expect(saved().blocks.first.text, content);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  for (final kind in [BlockKind.bullet, BlockKind.numbered]) {
    testWidgetsAtFixedTime(
      '${kind.name}: soft breaks stay inside, regular Enter still continues blocks',
      (tester) async {
        await open(
          tester,
          Note(
            title: 'Soft breaks ${kind.name}',
            blocks: [NoteBlock.text('Alpha', kind: kind)],
          ),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await input(tester, '\n');
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await input(tester, 'Beta');
        expect(saved().blocks.single.text, 'Alpha\nBeta');
        expect(saved().blocks.single.kind, kind);
        await softBreak(tester);
        await input(tester, 'Gamma');
        expect(saved().blocks.single.text, 'Alpha\nBeta\nGamma');
        await input(tester, '\n');
        expect(saved().blocks.length, 2);
        expect(saved().blocks.last.kind, kind);
        expect(saved().blocks.last.text, isEmpty);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  testWidgetsAtFixedTime(
    'empty text permits blank space before double Enter exits',
    (tester) async {
      final block = NoteBlock();
      await open(tester, Note(title: 'Blank text', blocks: [block]));
      await input(tester, '\n');
      expect(saved().blocks.single.copyText, '\n');
      expect(saved().blocks.single.id, block.id);
      await input(tester, '\n');
      expect(saved().blocks.length, 2);
      expect(saved().blocks.first.id, block.id);
      expect(
        saved().blocks.map((b) => b.kind),
        everyElement(BlockKind.paragraph),
      );
      await input(tester, 'Next thought');
      expect(saved().blocks.last.copyText, 'Next thought');
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'empty heading exits to plain text without another block',
    (tester) async {
      final block = NoteBlock(kind: BlockKind.heading2);
      await open(tester, Note(title: 'Empty heading', blocks: [block]));
      await input(tester, '\n');
      expect(saved().blocks.single.id, block.id);
      expect(saved().blocks.single.kind, BlockKind.paragraph);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'empty callout exits in place without inserting another empty block',
    (tester) async {
      final block = NoteBlock(kind: BlockKind.callout);
      await open(tester, Note(title: 'Empty callout', blocks: [block]));
      await input(tester, '\n');
      expect(saved().blocks.single.id, block.id);
      expect(saved().blocks.single.kind, BlockKind.paragraph);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  testWidgetsAtFixedTime(
    'block types no longer offer the redundant line-break command',
    (tester) async {
      await open(tester, Note(title: 'Simple block types'));
      await tapPill(tester, 'Add content to note');
      expect(find.byTooltip('New line in block'), findsNothing);
      expect(find.byTooltip('Text'), findsOneWidget);
      expect(field(tester).focusNode.hasFocus, true);
      expect(tester.takeException(), isNull);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.android),
  );

  test('multiline callouts stay together in Markdown export', () {
    final note = Note(
      title: 'Export',
      blocks: [
        NoteBlock.text(
          'Email: demo@example.test\n\nPassword: sample-only',
          kind: BlockKind.callout,
        ),
      ],
    );
    expect(
      noteMarkdown(note),
      contains('> 💡 Email: demo@example.test\n> \n> Password: sample-only'),
    );
  });
}
