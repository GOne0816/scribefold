import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/notes/presentation/slash_block_menu.dart';
import 'package:scribefold/features/notes/presentation/block_drag_feedback.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;
import 'fixed_time.dart';

void androidWidgets(String name, WidgetTesterCallback callback) =>
    testWidgetsAtFixedTime(
      name,
      callback,
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );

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
  tearDown(() {
    container.dispose();
  });
  Future<void> launch(WidgetTester tester) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      UncontrolledProviderScope(container: container, child: const NexaApp()),
    );
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, Note note) async {
    if (!container.read(notesProvider).any((n) => n.id == note.id)) {
      await container.read(notesProvider.notifier).put(note);
    }
    await launch(tester);
    await tester.tap(find.text(note.displayTitle));
    await tester.pumpAndSettle();
  }

  q.QuillEditor editor(WidgetTester tester, int index) =>
      tester.widget<q.QuillEditor>(find.byType(q.QuillEditor).at(index));
  Future<void> command(WidgetTester tester, String tooltip) =>
      tapPill(tester, tooltip);
  androidWidgets(
    'hold surface drags without grips, single tap enables text selection',
    (tester) async {
      final note = Note(
        title: 'Surface gestures',
        blocks: [
          NoteBlock.text('First editable paragraph'),
          NoteBlock.text('Second paragraph'),
          NoteBlock.text('Third paragraph'),
        ],
      );
      await open(tester, note);
      final surface = find.byKey(
        ValueKey('block-surface-${note.blocks.first.id}'),
      );
      await tester.tap(surface);
      await tester.pumpAndSettle();
      expect(editor(tester, 0).focusNode.hasFocus, true);
      await tester.longPressAt(
        tester.getTopLeft(find.byType(q.QuillEditor).first) +
            const Offset(35, 10),
      );
      await tester.pumpAndSettle();
      expect(editor(tester, 0).controller.selection.isCollapsed, false);
      expect(find.byKey(const ValueKey('drag-feedback')), findsNothing);
      editor(tester, 0).focusNode.unfocus();
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(surface));
      await tester.pump(const Duration(milliseconds: 550));
      expect(find.byKey(const ValueKey('drag-feedback')), findsNothing);
      await tester.pump(const Duration(milliseconds: 125));
      await gesture.moveBy(const Offset(0, 12));
      await tester.pump();
      expect(find.byKey(const ValueKey('drag-feedback')), findsOneWidget);
      final target =
          tester.getCenter(
            find.byKey(ValueKey('block-surface-${note.blocks.last.id}')),
          ) +
          const Offset(0, 35);
      await gesture.moveTo(target);
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveBy(const Offset(0, 60));
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks.last.id,
        note.blocks.first.id,
      );
      expect(find.byIcon(Icons.drag_indicator_rounded), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'drag to delete removes a parent and children, and Undo restores rich content',
    (tester) async {
      final note = Note(
        title: 'Drag deletion',
        blocks: [
          NoteBlock(
            delta: [
              {
                'insert': 'Parent',
                'attributes': {'bold': true},
              },
              {'insert': '\n'},
            ],
          ),
          NoteBlock.text('Child', depth: 1),
          NoteBlock.text('Keep this'),
        ],
      );
      await open(tester, note);
      final gesture = await tester.startGesture(
        tester.getCenter(
          find.byKey(ValueKey('block-surface-${note.blocks.first.id}')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1300));
      await gesture.moveBy(const Offset(0, 12));
      await tester.pumpAndSettle();
      await gesture.moveBy(const Offset(88, 0));
      await tester.pump();
      expect(
        tester
            .widget<BlockDragFeedback>(find.byType(BlockDragFeedback))
            .motion
            .value
            .delete,
        true,
      );
      expect(
        tester
            .widget<Icon>(find.byKey(const ValueKey('swipe-action-icon')))
            .icon,
        Icons.delete_outline_rounded,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.map((b) => b.text), [
        'Keep this',
      ]);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.map((b) => b.text), [
        'Parent',
        'Child',
        'Keep this',
      ]);
      expect(
        container
            .read(notesProvider)
            .single
            .blocks
            .first
            .delta
            .first['attributes']['bold'],
        true,
      );
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'drag deletion works for code near the document end without reordering',
    (tester) async {
      final note = Note(
        title: 'End of document deletion',
        blocks: [
          NoteBlock.text(List.filled(12, 'A wrapped QA sentence.').join(' ')),
          NoteBlock.text('Second paragraph'),
          NoteBlock.text('final qa = 42;', kind: BlockKind.code),
          NoteBlock(),
        ],
      );
      await open(tester, note);
      final gesture = await tester.startGesture(
        tester.getCenter(
          find.byKey(ValueKey('block-surface-${note.blocks[2].id}')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 800));
      await gesture.moveBy(const Offset(0, 12));
      await tester.pumpAndSettle();
      await gesture.moveBy(const Offset(88, 0));
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester
            .widget<BlockDragFeedback>(find.byType(BlockDragFeedback))
            .motion
            .value
            .delete,
        true,
      );
      expect(
        tester
            .widget<Icon>(find.byKey(const ValueKey('swipe-action-icon')))
            .icon,
        Icons.delete_outline_rounded,
      );
      await gesture.up();
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.map((b) => b.id), [
        note.blocks[0].id,
        note.blocks[1].id,
        note.blocks[3].id,
      ]);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks.map((b) => b.id),
        note.blocks.map((b) => b.id),
      );
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'pill submenus retain keyboard and viewport, code contrast follows theme',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Keyboard panel',
          blocks: [
            NoteBlock.text(
              List.filled(30, 'A line to keep visible.').join(' '),
            ),
          ],
        ),
      );
      final e = editor(tester, 0);
      e.focusNode.requestFocus();
      e.controller.updateSelection(
        TextSelection.collapsed(offset: e.controller.document.length - 1),
        q.ChangeSource.local,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final height = tester.getSize(find.byType(CustomScrollView)).height;
      await command(tester, 'Block type');

      expect(
        tester.getSize(find.byType(CustomScrollView)).height,
        closeTo(height, 2),
      );
      expect(find.byKey(const ValueKey('keyboard-replacement')), findsNothing);
      expect(find.byTooltip('Back to tools'), findsOneWidget);
      expect(find.byTooltip('Text formatting'), findsNothing);
      await tapPill(tester, 'Code block');
      expect(
        container.read(notesProvider).single.blocks.first.kind,
        BlockKind.code,
      );
      for (final mode in [ThemeMode.dark, ThemeMode.light]) {
        await container.read(themeModeProvider.notifier).set(mode);
        await tester.pumpAndSettle();
        final code = editor(tester, 0).config.customStyles!.paragraph!;
        final id = container.read(notesProvider).single.blocks.first.id;
        final frame = tester.widget<Container>(
          find.byKey(ValueKey('block-frame-$id')),
        );
        // Inline code now uses the shared span painter. Measure the actual
        // block surface here, rather than its transparent legacy inline fill.
        final a = code.style.color!.computeLuminance(),
            b = (frame.decoration! as BoxDecoration).color!.computeLuminance();
        expect((math.max(a, b) + .05) / (math.min(a, b) + .05), greaterThan(7));
      }
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'scrolling toolbar adds a child, timestamps are visible, root numbering stays continuous',
    (tester) async {
      final note = Note(
        title: 'Nested writing',
        blocks: [
          NoteBlock.text('Example', kind: BlockKind.numbered),
          NoteBlock.text('Example 2', kind: BlockKind.numbered),
        ],
      );
      await open(tester, note);
      editor(tester, 0).focusNode.requestFocus();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('note-timestamps')), findsOneWidget);
      await command(tester, 'Add child block');
      expect(container.read(notesProvider).single.blocks.map((b) => b.depth), [
        0,
        1,
        0,
      ]);
      await command(tester, 'Block type');
      await tapPill(tester, 'Bullet list');
      await tester.pumpAndSettle();
      expect(
        container.read(notesProvider).single.blocks[1].kind,
        BlockKind.bullet,
      );
      expect(
        tester
            .widget<Text>(find.byKey(ValueKey('number-${note.blocks.last.id}')))
            .data,
        '2.',
      );
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'Enter keeps existing children with a numbered parent and an empty child returns to its parent list',
    (tester) async {
      final note = Note(
        title: 'List continuation',
        blocks: [
          NoteBlock.text('First', kind: BlockKind.numbered),
          NoteBlock.text('Nested detail', kind: BlockKind.bullet, depth: 1),
          NoteBlock.text('Second', kind: BlockKind.numbered),
        ],
      );
      await open(tester, note);
      final first = editor(tester, 0);
      first.focusNode.requestFocus();
      first.controller.updateSelection(
        TextSelection.collapsed(offset: first.controller.document.length - 1),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      first.controller.replaceText(
        first.controller.document.length - 1,
        0,
        '\n',
        TextSelection.collapsed(offset: first.controller.document.length),
      );
      await tester.pumpAndSettle();
      var blocks = container.read(notesProvider).single.blocks;
      expect(blocks.map((b) => b.text), [
        'First',
        'Nested detail',
        '',
        'Second',
      ]);
      expect(blocks.map((b) => b.depth), [0, 1, 0, 0]);
      await command(tester, 'Indent block');
      await command(tester, 'Block type');
      await tapPill(tester, 'Bullet list');
      await tester.pumpAndSettle();
      final empty = editor(tester, 2);
      empty.controller.replaceText(
        1,
        0,
        '\n',
        const TextSelection.collapsed(offset: 2),
      );
      await tester.pumpAndSettle();
      blocks = container.read(notesProvider).single.blocks;
      expect(blocks[2].depth, 0);
      expect(blocks[2].kind, BlockKind.numbered);
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'pill groups formatting behind back navigation without hiding the keyboard',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Pill navigation',
          blocks: [NoteBlock.text('Select this text')],
        ),
      );
      final e = editor(tester, 0);
      e.focusNode.requestFocus();
      e.controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 7),
        q.ChangeSource.local,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      final hidden = tester.testTextInput.log
          .where((c) => c.method == 'TextInput.hide')
          .length;
      final height = tester.getSize(find.byType(FormattingToolbar)).height;
      await tapPill(tester, 'Block type');
      expect(find.byTooltip('Text formatting'), findsNothing);
      expect(find.byTooltip('Back to tools'), findsOneWidget);
      await tapPill(tester, 'Back to tools');
      await tapPill(tester, 'Text formatting');
      final formatHeight = tester
          .getSize(find.byType(FormattingToolbar))
          .height;
      expect(formatHeight, greaterThan(height));
      expect(find.byTooltip('Block type'), findsNothing);
      for (final name in [
        'Bold',
        'Italic',
        'Underline',
        'Strike',
        'Highlight',
        'Inline code',
        'Link',
      ]) {
        expect(find.byTooltip(name), findsOneWidget);
      }
      await tapPill(tester, 'Bold');
      expect(
        container
            .read(notesProvider)
            .single
            .blocks
            .first
            .delta
            .first['attributes']['bold'],
        true,
      );
      expect(
        tester.getSize(find.byType(FormattingToolbar)).height,
        closeTo(formatHeight, .5),
      );
      expect(
        tester.testTextInput.log
            .where((c) => c.method == 'TextInput.hide')
            .length,
        hidden,
      );
      expect(tester.takeException(), isNull);
    },
  );

  androidWidgets(
    'slash menu filters at the caret and replaces only the command line',
    (tester) async {
      final note = Note(
        title: 'Slash commands',
        blocks: [NoteBlock.text('Before\n\nAfter')],
      );
      await open(tester, note);
      await tester.tap(
        find.byKey(ValueKey('block-surface-${note.blocks.single.id}')),
      );
      await tester.pumpAndSettle();

      final controller = editor(tester, 0).controller;
      controller.replaceText(
        8,
        0,
        'see/check',
        const TextSelection.collapsed(offset: 17),
      );
      await tester.pumpAndSettle();
      final picker = find.byType(SlashBlockMenu);
      expect(picker, findsNothing);
      controller.replaceText(
        8,
        9,
        '/',
        const TextSelection.collapsed(offset: 9),
      );
      await tester.pumpAndSettle();

      final list = find.descendant(of: picker, matching: find.byType(ListView));
      expect(tester.getSize(list).width, lessThanOrEqualTo(208));
      expect(tester.getSize(list).height, lessThanOrEqualTo(184));
      final calendar = find.widgetWithText(ListTile, 'Calendar');
      expect(calendar.hitTestable(), findsNothing);
      await tester.scrollUntilVisible(
        calendar,
        64,
        scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
      );
      expect(calendar.hitTestable(), findsOneWidget);

      controller.replaceText(
        9,
        0,
        'check',
        const TextSelection.collapsed(offset: 14),
      );
      await tester.pumpAndSettle();

      final option = find.widgetWithText(ListTile, 'Checklist');
      expect(option, findsOneWidget);
      expect(find.widgetWithText(ListTile, 'Calendar'), findsNothing);
      expect(
        tester.getTopLeft(option).dy -
            tester.getTopLeft(find.byType(q.QuillEditor).first).dy,
        lessThan(140),
      );
      await tester.tap(option);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 800));
      final blocks = container.read(notesProvider).single.blocks;
      expect(blocks.map((b) => b.kind), [
        BlockKind.paragraph,
        BlockKind.checklist,
        BlockKind.paragraph,
      ]);
      expect(blocks.map((b) => b.text.trim()), ['Before', '', 'After']);
      expect(picker, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  androidWidgets(
    'plain text and headings use placeholders, and one timestamp changes after editing',
    (tester) async {
      await launch(tester);
      await tester.tap(find.byTooltip('Create a note'));
      await tester.pumpAndSettle();
      final note = container.read(notesProvider).single;
      var label = tester
          .widget<Text>(find.byKey(const ValueKey('note-timestamps')))
          .data!;
      expect(label, startsWith('Created '));
      expect(label, isNot(contains('Updated')));
      expect(
        find.text('Start writing or type / to add a block...'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Container>(
              find.byKey(ValueKey('block-surface-${note.blocks.first.id}')),
            )
            .decoration,
        isNull,
      );
      editor(tester, 0).controller.replaceText(
        1,
        0,
        'An idea',
        const TextSelection.collapsed(offset: 8),
      );
      await tester.pumpAndSettle();
      label = tester
          .widget<Text>(find.byKey(const ValueKey('note-timestamps')))
          .data!;
      expect(label, startsWith('Updated '));
      expect(label, isNot(contains('Created')));
      await tapPill(tester, 'Text');
      await tapPill(tester, 'Heading 1');
      expect(find.text('Heading 1'), findsOneWidget);
      await tapPill(tester, 'Heading 2');
      expect(find.text('Heading 2'), findsOneWidget);
      await tapPill(tester, 'Heading 3');
      expect(find.text('Heading 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  androidWidgets(
    'code can be followed by text between blocks, and custom gaps persist with Undo',
    (tester) async {
      final note = Note(
        title: 'Code and spacing',
        blocks: [
          NoteBlock.text('print(1);', kind: BlockKind.code),
          NoteBlock.text('Following text'),
        ],
      );
      await open(tester, note);
      editor(tester, 0).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Text');
      expect(container.read(notesProvider).single.blocks.map((b) => b.kind), [
        BlockKind.code,
        BlockKind.paragraph,
        BlockKind.paragraph,
      ]);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      final code = editor(tester, 0);
      code.focusNode.requestFocus();
      await tester.pumpAndSettle();
      for (var i = 0; i < 2; i++) {
        final end = code.controller.document.length - 1;
        code.controller.replaceText(
          end,
          0,
          '\n',
          TextSelection.collapsed(offset: end + 1),
        );
        await tester.pumpAndSettle();
      }
      var blocks = container.read(notesProvider).single.blocks;
      expect(blocks.map((b) => b.text), ['print(1);', '', 'Following text']);
      expect(blocks[1].kind, BlockKind.paragraph);
      editor(tester, 0).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'More spacing');
      await tapPill(tester, 'More spacing');
      blocks = container.read(notesProvider).single.blocks;
      expect(
        Note.fromJson(container.read(notesProvider).single.toJson())
            .blocks
            .first
            .gapAfter,
        24,
      );
      final first = find.byKey(ValueKey('block-surface-${blocks.first.id}'));
      final next = find.byKey(ValueKey('block-surface-${blocks[1].id}'));
      expect(
        tester.getTopLeft(next).dy - tester.getBottomLeft(first).dy,
        closeTo(30, 1),
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.first.gapAfter, 12);
      expect(tester.takeException(), isNull);
    },
  );

  androidWidgets(
    'move buttons carry children and keyboard metrics never shift the document',
    (tester) async {
      final note = Note(
        title: 'Move with buttons',
        blocks: [
          NoteBlock.text('First'),
          NoteBlock.text('Child', depth: 1),
          NoteBlock.text('Second'),
        ],
      );
      await open(tester, note);
      editor(tester, 0).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Move block down');
      expect(container.read(notesProvider).single.blocks.map((b) => b.text), [
        'Second',
        'First',
        'Child',
      ]);
      await tapPill(tester, 'Move block up');
      expect(container.read(notesProvider).single.blocks.map((b) => b.text), [
        'First',
        'Child',
        'Second',
      ]);
      final controller = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final offset = controller.offset;
      final position = tester.getTopLeft(
        find.byKey(ValueKey('block-surface-${note.blocks.first.id}')),
      );
      final height = tester.getSize(find.byType(CustomScrollView)).height;
      for (final inset in [140.0, 320.0, 0.0]) {
        tester.view.viewInsets = FakeViewPadding(bottom: inset);
        await tester.pumpAndSettle();
        expect(controller.offset, closeTo(offset, .5));
        expect(
          tester.getTopLeft(
            find.byKey(ValueKey('block-surface-${note.blocks.first.id}')),
          ),
          position,
        );
        expect(tester.getSize(find.byType(CustomScrollView)).height, height);
      }
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'root dock keeps Block reachable while scrolling and can pick a callout',
    (tester) async {
      await open(
        tester,
        Note(title: 'Icon rail', blocks: [NoteBlock.text('A thought')]),
      );
      tester.view.physicalSize = const Size(320, 760);
      await tester.pumpAndSettle();
      editor(tester, 0).focusNode.requestFocus();
      await tester.pumpAndSettle();
      final pill = find.byType(FormattingToolbar);
      final plus = find.byKey(const ValueKey('pill-add'));
      final before = tester.getRect(plus);
      final rail = find.byKey(const ValueKey('pill-root'));
      expect(
        find.descendant(of: pill, matching: find.text('Block')),
        findsOneWidget,
      );
      expect(find.byTooltip('Delete block'), findsNothing);
      expect(find.byTooltip('Layout and spacing'), findsNothing);
      expect(find.byTooltip('Block actions'), findsOneWidget);
      expect(find.byTooltip('Move block up'), findsNothing);
      expect(find.byTooltip('More spacing'), findsNothing);
      for (final dx in [-650.0, 650.0, -650.0]) {
        await tester.drag(rail, Offset(dx, 0));
        await tester.pumpAndSettle();
        expect(tester.getRect(plus), before);
        expect(tester.getRect(pill).contains(before.topLeft), true);
        expect(tester.getRect(pill).contains(before.bottomRight), true);
      }
      await tester.tap(plus);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to tools'), findsOneWidget);
      for (final group in ['Writing', 'Layout', 'Insert']) {
        expect(find.text(group).hitTestable(), findsOneWidget);
      }
      expect(find.byTooltip('Text').hitTestable(), findsOneWidget);
      await tapPill(tester, 'Callout');
      expect(
        container.read(notesProvider).single.blocks.first.kind,
        BlockKind.callout,
      );
      expect(find.byKey(const ValueKey('pill-add')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  androidWidgets(
    'Text starts selected and remains one insert-or-reuse command preserving code',
    (tester) async {
      final note = Note(
        title: 'Unified Text',
        blocks: [
          NoteBlock.text('Keep this paragraph'),
          NoteBlock.text('print(42);', kind: BlockKind.code),
        ],
      );
      await open(tester, note);
      // Opening an existing note before focusing any block defaults to Text.
      await tapPill(tester, 'Block type');
      expect(find.byTooltip('Text'), findsOneWidget);
      expect(find.byTooltip('Add text block'), findsNothing);
      expect(
        find.ancestor(
          of: find.byTooltip('Text'),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && widget.properties.selected == true,
          ),
        ),
        findsOneWidget,
      );
      await tapPill(tester, 'Back to tools');
      editor(tester, 0).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Text');
      expect(container.read(notesProvider).single.blocks.map((b) => b.text), [
        'Keep this paragraph',
        '',
        'print(42);',
      ]);
      await tapPill(tester, 'Text');
      expect(container.read(notesProvider).single.blocks.length, 3);
      await tapPill(tester, 'Heading 1');
      await tapPill(tester, 'Text');
      expect(
        container.read(notesProvider).single.blocks[1].kind,
        BlockKind.paragraph,
      );
      expect(container.read(notesProvider).single.blocks.length, 3);
      editor(tester, 2).focusNode.requestFocus();
      await tester.pumpAndSettle();
      await tapPill(tester, 'Text');
      final blocks = container.read(notesProvider).single.blocks;
      expect(blocks.length, 4);
      expect(blocks[2].kind, BlockKind.code);
      expect(blocks[2].text, 'print(42);');
      expect(blocks.last.kind, BlockKind.paragraph);
      expect(tester.takeException(), isNull);
    },
  );

  for (final paddedTarget in [false, true]) {
    androidWidgets(
      'native selection handles expand both ends from ${paddedTarget ? 'padded touch target' : 'visible handle'}',
      (tester) async {
        final text = 'one two three four five six seven eight nine ten';
        final note = Note(
          title: 'Selection handles',
          blocks: [NoteBlock.text(text), NoteBlock.text('Another paragraph')],
        );
        await open(tester, note);
        final field = find.byType(q.QuillEditor).first;
        await tester.tapAt(tester.getTopLeft(field) + const Offset(35, 10));
        await tester.pumpAndSettle();
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        final first = editor(tester, 0);
        final render = first.config.editorKey!.currentState!.renderEditor;
        final word = render.getLocalRectForCaret(
          const TextPosition(offset: 10),
        );
        await tester.longPressAt(render.localToGlobal(word.center));
        await tester.pumpAndSettle();
        final original = first.controller.selection;
        expect(original.isCollapsed, false);
        final handles = find.byWidgetPredicate(
          (widget) => widget is GestureDetector && widget.onPanUpdate != null,
        );
        expect(handles, findsNWidgets(2));
        Future<void> dragHandle(Finder handle, double distance) async {
          final rect = tester.getRect(handle);
          final touch = paddedTarget
              ? Offset(
                  distance > 0 ? rect.right - 2 : rect.left + 2,
                  rect.center.dy,
                )
              : rect.center;
          final gesture = await tester.startGesture(touch);
          await tester.pump();
          expect(first.focusNode.hasFocus, true);
          expect(first.controller.selection.isCollapsed, false);
          await gesture.moveBy(Offset(distance.sign * 20, 0));
          await tester.pump();
          await gesture.moveBy(Offset(distance, distance > 0 ? 24 : 0));
          await tester.pump();
          await gesture.up();
          await tester.pumpAndSettle();
          expect(first.focusNode.hasFocus, true);
          expect(first.controller.selection.isCollapsed, false);
        }

        await dragHandle(handles.last, 100);
        expect(first.controller.selection.end, greaterThan(original.end));
        final end = first.controller.selection.end;
        await dragHandle(handles.first, -80);
        expect(first.controller.selection.start, lessThan(original.start));
        expect(first.controller.selection.end, end);
        expect(find.byKey(const ValueKey('drag-feedback')), findsNothing);
        final selected = first.controller.selection;
        await tapPill(tester, 'Bold');
        expect(first.controller.selection, selected);
        expect(container.read(notesProvider).single.blocks.first.text, text);
        final dockTop = tester.getTopLeft(find.byType(FormattingToolbar)).dy;
        await tester.tapAt(Offset(150, dockTop - 16));
        await tester.pumpAndSettle();
        expect(first.controller.selection.isCollapsed, true);
        expect(first.focusNode.hasFocus, false);
        expect(tester.takeException(), isNull);
      },
    );
  }

  androidWidgets(
    'formatting keeps a range for tools, then outside taps and another editor dismiss it',
    (tester) async {
      final note = Note(
        title: 'Selection behavior',
        blocks: [
          NoteBlock.text('Select these words'),
          NoteBlock.text('Another paragraph'),
        ],
      );
      await open(tester, note);
      final first = editor(tester, 0);
      Future<void> select() async {
        first.focusNode.requestFocus();
        first.controller.updateSelection(
          const TextSelection(baseOffset: 1, extentOffset: 7),
          q.ChangeSource.local,
        );
        await tester.pumpAndSettle();
      }

      await select();
      await tapPill(tester, 'Bold');
      expect(first.controller.selection.isCollapsed, false);
      await tapPill(tester, 'Italic');
      expect(first.controller.selection.isCollapsed, false);
      await tester.tap(find.byKey(const ValueKey('note-title')));
      await tester.pumpAndSettle();
      expect(first.controller.selection.isCollapsed, true);
      await select();
      await tapPill(tester, 'Underline');
      expect(first.controller.selection.isCollapsed, false);
      // Blank document area dismisses, without appending a paragraph as a side effect.
      await tester.tapAt(const Offset(150, 600));
      await tester.pumpAndSettle();
      expect(first.controller.selection.isCollapsed, true);
      expect(first.focusNode.hasFocus, false);
      expect(container.read(notesProvider).single.blocks.length, 2);
      await select();
      await tester.tap(
        find.byKey(ValueKey('block-surface-${note.blocks[1].id}')),
      );
      await tester.pumpAndSettle();
      expect(first.controller.selection.isCollapsed, true);
      expect(editor(tester, 1).focusNode.hasFocus, true);
      final attrs = container
          .read(notesProvider)
          .single
          .blocks
          .first
          .delta
          .first['attributes'];
      expect(attrs['bold'], true);
      expect(attrs['italic'], true);
      expect(attrs['underline'], true);
      expect(tester.takeException(), isNull);
    },
  );
}
