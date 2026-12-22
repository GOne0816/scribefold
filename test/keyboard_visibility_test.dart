import 'fixed_time.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart' as q;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:scribefold/main.dart';
import 'package:scribefold/features/notes/application/notes_controller.dart';
import 'package:scribefold/features/notes/domain/note.dart';
import 'package:scribefold/features/notes/domain/calculation.dart';
import 'package:scribefold/features/notes/presentation/formatting_toolbar.dart';
import 'package:scribefold/features/settings/preferences.dart';

import 'ui_test.dart' show MemoryLocalStore;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ProviderContainer container;
  setUpAll(() async {
    for (final entry in {
      'SpaceGrotesk': 'assets/fonts/SpaceGrotesk.ttf',
      'Roboto': 'assets/fonts/Roboto-Regular.ttf',
      'MaterialIcons': 'fonts/MaterialIcons-Regular.otf',
    }.entries) {
      await (FontLoader(
        entry.key,
      )..addFont(rootBundle.load(entry.value))).load();
    }
  });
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
  Future<void> open(WidgetTester tester, Note note) async {
    tester.view.physicalSize = const Size(420, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await container.read(notesProvider.notifier).put(note);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const RepaintBoundary(
          key: ValueKey('keyboard-capture'),
          child: NexaApp(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(note.title));
    await tester.pumpAndSettle();
  }

  q.QuillEditor focused(WidgetTester tester) => tester
      .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
      .singleWhere((e) => e.focusNode.hasFocus);
  Rect caretRect(WidgetTester tester) {
    final editor = focused(tester);
    final render = editor.config.editorKey!.currentState!.renderEditor;
    final local = render.getLocalRectForCaret(
      TextPosition(offset: editor.controller.selection.extentOffset),
    );
    return Rect.fromPoints(
      render.localToGlobal(local.topLeft),
      render.localToGlobal(local.bottomRight),
    );
  }

  void expectVisible(WidgetTester tester) {
    final caret = caretRect(tester);
    final keyboardTop =
        (tester.view.physicalSize.height - tester.view.viewInsets.bottom) /
        tester.view.devicePixelRatio;
    final toolbarTop = tester.getTopLeft(find.byType(FormattingToolbar)).dy;
    expect(
      caret.bottom,
      lessThanOrEqualTo(math.min(keyboardTop, toolbarTop) - 8),
      reason: 'The caret must stay above both the keyboard and formatting controls.',
    );
    expect(
      caret.top,
      greaterThanOrEqualTo(tester.getBottomLeft(find.byType(AppBar)).dy),
      reason: 'The caret must not scroll behind the header.',
    );
    expect(tester.takeException(), isNull);
  }

  Future<void> input(WidgetTester tester, String text) async {
    final c = focused(tester).controller;
    final before = c.document.toPlainText();
    final selection = c.selection;
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: before.replaceRange(selection.start, selection.end, text),
        selection: TextSelection.collapsed(
          offset: selection.start + text.length,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgetsAtFixedTime(
    'Calendar fields keep Save usable above the Android keyboard',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Calendar form',
          blocks: [NoteBlock(kind: BlockKind.calendar)],
        ),
      );
      await tester.tap(find.byTooltip('Add calendar item'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repeating cycle'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.first, 'Workout');
      await tester.enterText(fields.last, '4');
      tester.view.viewInsets = const FakeViewPadding(bottom: 390);
      await tester.pumpAndSettle();

      expect(find.byType(FormattingToolbar), findsNothing);
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      expect(tester.getRect(save).bottom, lessThanOrEqualTo(530));
      await tester.tap(save);
      await tester.pumpAndSettle();
      final cycle = container
          .read(notesProvider)
          .single
          .blocks
          .single
          .calendar!
          .repeats
          .single;
      expect(cycle.title, 'Workout');
      expect(cycle.tracker.cycleSize, 4);
    },
  );

  testWidgetsAtFixedTime(
    'a new text block tells the keyboard it is at the start of a line',
    (tester) async {
      await open(tester, Note(title: 'Capitalization example'));
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      editor.focusNode.requestFocus();
      await tester.pumpAndSettle();

      final config = tester.testTextInput.log.lastWhere(
        (call) => call.method == 'TextInput.setClient',
      );
      expect(
        (config.arguments as List).last['textCapitalization'],
        'TextCapitalization.sentences',
      );
      expect(tester.testTextInput.editingState!['text'], '\n\n');
      expect(tester.testTextInput.editingState!['selectionBase'], 1);
      expect(editor.controller.document.toPlainText(), '\u200B\n');
      tester.testTextInput.updateEditingValue(
        const TextEditingValue(
          text: '\nHello\n',
          selection: TextSelection.collapsed(offset: 6),
        ),
      );
      await tester.pumpAndSettle();
      expect(container.read(notesProvider).single.blocks.single.text, 'Hello');
    },
  );

  testWidgetsAtFixedTime(
    'inline arithmetic writes one result into the note and can be undone',
    (tester) async {
      await open(
        tester,
        Note(title: 'Inline example', blocks: [NoteBlock.text('12 * 4')]),
      );
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      editor.focusNode.requestFocus();
      await tester.pumpAndSettle();

      Future<void> type(String text) async {
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: '\n$text\n',
            selection: TextSelection.collapsed(offset: text.length + 1),
          ),
        );
        await tester.pumpAndSettle();
      }

      await type('12 * 4=');
      NoteBlock saved() => container.read(notesProvider).single.blocks.single;
      expect(saved().text, '12 * 4 = 48');
      expect(
        focused(tester).controller.selection.extentOffset,
        '12 * 4 = 48'.length + 1,
      );
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(saved().text, '12 * 4');
      tester
          .widget<q.QuillEditor>(find.byType(q.QuillEditor))
          .focusNode
          .requestFocus();
      await tester.pumpAndSettle();
      await type('Total: {{10 / 4}');
      await type('Total: {{10 / 4}}');
      expect(saved().text, 'Total: 10 / 4 = 2.5');
      await type('5 / 0');
      await type('5 / 0=');
      expect(saved().text, '5 / 0=');
    },
  );

  test('labeled calculation accepts arithmetic at a boundary', () {
    expect(
      Calculation.inlineCompletion('Protein 3150+1699 ', '=')?.text,
      '= 4849',
    );
    expect(
      Calculation.inlineCompletion(
        'Kashish takes/returns 500+1200-300',
        '=',
      )?.text,
      ' = 1400',
    );
    expect(
      Calculation.inlineCompletion('Price: ₹(3150+1699) / 2', '=')?.text,
      ' = 2424.5',
    );
    for (final item in {
      'Amount 1,200+300': ' = 1500',
      'Budget ₹1,25,000 + 500': ' = 125500',
      'Discount 200 × 10%': ' = 20',
    }.entries) {
      final completion = Calculation.inlineCompletion(item.key, '=');
      expect(completion?.text, item.value, reason: item.key);
      expect(completion?.replaceLength, 0);
    }
    expect(Calculation.inlineCompletion('Ticket {{123-456}', '}'), (
      replaceLength: 10,
      text: '123-456 = -333',
    ));
    for (final line in [
      'Ticket 123-456',
      'Date 2026-12-22',
      'Amount 12,34+300',
      'SKU3150+1699',
      'Protein 3150',
      'Protein 3150+',
      'Check 15 / 0',
      'URL https://example.test/2+3',
    ]) {
      expect(Calculation.inlineCompletion(line, '='), isNull, reason: line);
    }
  });

  testWidgetsAtFixedTime(
    'equals finds arithmetic after text in prose and checklists',
    (tester) async {
      const protein = 'Protein 3150+1699';
      const debt = '(Kashish takes/returns 500+1200-300';
      final paragraph = NoteBlock.text(protein);
      final checklist = NoteBlock.text(
        '$debt ?)',
        kind: BlockKind.checklist,
        checked: true,
      );
      await open(
        tester,
        Note(title: 'Labeled arithmetic', blocks: [paragraph, checklist]),
      );

      final editors = tester
          .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
          .toList();
      Future<void> typeEquals(int block, String content) async {
        editors[block].focusNode.requestFocus();
        await tester.pumpAndSettle();
        tester.testTextInput.updateEditingValue(
          TextEditingValue(
            text: '\n$content\n',
            selection: TextSelection.collapsed(
              offset: content.indexOf('=') + 2,
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await typeEquals(0, '$protein=');
      await typeEquals(1, '$debt= ?)');
      Note saved() => container.read(notesProvider).single;
      expect(saved().blocks.map((block) => block.text), [
        '$protein = 4849',
        '$debt = 1400)',
      ]);
      expect(saved().blocks.last.kind, BlockKind.checklist);
      expect(saved().blocks.last.checked, isTrue);
      await tester.tap(find.byTooltip('Undo'));
      await tester.pumpAndSettle();
      expect(saved().blocks.last.text, '$debt ?)');
    },
  );

  testWidgetsAtFixedTime(
    'tapping the next text block transfers input without a keyboard hide',
    (tester) async {
      final first = NoteBlock.text('First paragraph to edit.');
      final second = NoteBlock.text('Second paragraph to edit.');
      await open(
        tester,
        Note(title: 'Continuous editing', blocks: [first, second]),
      );
      final editors = tester
          .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
          .toList();
      editors.first.focusNode.requestFocus();
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      editors.first.controller.updateSelection(
        const TextSelection(baseOffset: 1, extentOffset: 4),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      tester.testTextInput.log.clear();

      final target = find.byKey(ValueKey('block-surface-${second.id}'));
      final gesture = await tester.startGesture(tester.getCenter(target));
      await tester.pump();
      expect(editors.first.focusNode.hasFocus, isTrue);
      await gesture.up();
      await tester.pumpAndSettle();

      expect(focused(tester).controller, same(editors.last.controller));
      expect(editors.first.controller.selection.isCollapsed, isTrue);
      final methods = tester.testTextInput.log
          .map((call) => call.method)
          .toList();
      expect(methods, isNot(contains('TextInput.hide')));
      expect(
        methods.where((method) => method == 'TextInput.setClient'),
        hasLength(1),
      );
      expect(
        methods.where((method) => method == 'TextInput.show').length,
        lessThanOrEqualTo(1),
      );
      await input(tester, ' typed');
      final blocks = container.read(notesProvider).single.blocks;
      expect(blocks.first.text, first.text);
      expect(blocks.last.text, contains(' typed'));
    },
    variant: const TargetPlatformVariant({TargetPlatform.android}),
  );

  testWidgetsAtFixedTime(
    'keyboard animation, wrapped typing and multiline paste keep the actual caret visible',
    (tester) async {
      final note = Note(
        title: 'Case study for your portfolio',
        color: 'pink',
        blocks: [
          NoteBlock.text('An introduction to the project.'),
          NoteBlock.text(
            List.filled(150, 'Research and thoughtful design.').join(' '),
          ),
        ],
      );
      await open(tester, note);
      final last = tester
          .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
          .last;
      last.focusNode.requestFocus();
      last.controller.updateSelection(
        TextSelection.collapsed(offset: last.controller.document.length - 1),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      for (final height in [120.0, 250.0, 340.0]) {
        final viewport = tester
            .widget<CustomScrollView>(find.byType(CustomScrollView))
            .controller!;
        final before = viewport.offset;
        tester.view.viewInsets = FakeViewPadding(bottom: height);
        await tester.pumpAndSettle();
        expect(viewport.offset, closeTo(before, .5));
        await input(tester, ' continued');
        expectVisible(tester);
      }
      await input(
        tester,
        List.filled(50, 'More detail while the keyboard is open.').join(' '),
      );
      expectVisible(tester);
      await input(tester, List.generate(12, (i) => '\nPasted line $i').join());
      expectVisible(tester);
      await expectLater(
        find.byKey(const ValueKey('keyboard-capture')),
        matchesGoldenFile('goldens/keyboard-editor.png'),
      );
    },
  );

  testWidgetsAtFixedTime(
    'expanding any two-row pill reveals the caret smoothly and keyboard dismissal resets the dock',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Editing with more room',
          blocks: [
            NoteBlock.text(List.generate(38, (i) => 'Line $i').join('\n')),
          ],
        ),
      );
      final editor = tester.widget<q.QuillEditor>(find.byType(q.QuillEditor));
      editor.focusNode.requestFocus();
      final selection = TextSelection.collapsed(
        offset: editor.controller.document.length - 1,
      );
      editor.controller.updateSelection(selection, q.ChangeSource.local);
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();

      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final hidesBefore = tester.testTextInput.log
          .where((call) => call.method == 'TextInput.hide')
          .length;
      final toolbar = find.byType(FormattingToolbar);
      // Position the last line where the writing toolbar fits, then open
      // the block picker and check that the keyboard and selection stay put.
      final writingTop = tester.getTopLeft(toolbar).dy;
      scroll.jumpTo(scroll.offset + caretRect(tester).bottom - writingTop + 30);
      await tester.pump();
      expect(caretRect(tester).bottom, closeTo(writingTop - 30, 1));
      final startingOffset = scroll.offset;

      await tester.tap(find.byTooltip('Add content to note'));
      await tester.pump();
      expect(scroll.offset, closeTo(startingOffset, .5));
      expect(find.byTooltip('Back to tools'), findsOneWidget);
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));
      final movingOffset = scroll.offset;
      expect(movingOffset, greaterThan(startingOffset));
      expectVisible(tester);
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(movingOffset));
      expectVisible(tester);
      expect(editor.controller.selection, selection);
      expect(
        tester.testTextInput.log
            .where((call) => call.method == 'TextInput.hide')
            .length,
        hidesBefore,
      );

      final revealedOffset = scroll.offset;
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(find.byTooltip('Back to tools'), findsNothing);
      expect(find.byTooltip('Add content to note'), findsOneWidget);
      expect(editor.focusNode.hasFocus, isFalse);
      expect(scroll.offset, closeTo(revealedOffset, .5));

      editor.focusNode.requestFocus();
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Add content to note'), findsOneWidget);
      expectVisible(tester);

      final rootTop = tester.getTopLeft(toolbar).dy;
      scroll.jumpTo(scroll.offset + caretRect(tester).bottom - rootTop + 30);
      await tester.pump();
      final beforeClose = scroll.offset;
      await tester.tap(find.byTooltip('Add content to note'));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));
      final interruptedOffset = scroll.offset;
      expect(interruptedOffset, greaterThan(beforeClose));

      tester.view.viewInsets = const FakeViewPadding(bottom: 140);
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(interruptedOffset, .5));
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(interruptedOffset, .5));
      expect(find.byTooltip('Add content to note'), findsOneWidget);
    },
  );

  testWidgetsAtFixedTime(
    'a long multiline title also scrolls its caret above the keyboard',
    (tester) async {
      await open(
        tester,
        Note(title: 'Project notes', blocks: [NoteBlock.text('Body text')]),
      );
      final title = find.byKey(const ValueKey('note-title'));
      await tester.tap(title);
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pumpAndSettle();
      final text = List.filled(10, 'A longer project title').join('\n');
      tester.testTextInput.updateEditingValue(
        TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        ),
      );
      await tester.pumpAndSettle();
      final editable = tester.state<EditableTextState>(
        find.descendant(of: title, matching: find.byType(EditableText)),
      );
      final render = editable.renderEditable;
      final caret = render.getLocalRectForCaret(
        TextPosition(offset: text.length),
      );
      expect(
        render.localToGlobal(caret.bottomRight).dy,
        lessThan(tester.getTopLeft(find.byType(FormattingToolbar)).dy),
      );
      expect(container.read(notesProvider).single.title, text);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgetsAtFixedTime(
    'repeated Enter, typing and rotation keep new paragraphs above the keyboard',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'Keep writing',
          color: 'amber',
          blocks: [NoteBlock.text('First idea')],
        ),
      );
      final first = tester.widget<q.QuillEditor>(
        find.byType(q.QuillEditor).first,
      );
      first.focusNode.requestFocus();
      first.controller.updateSelection(
        TextSelection.collapsed(offset: first.controller.document.length - 1),
        q.ChangeSource.local,
      );
      tester.view.viewInsets = const FakeViewPadding(bottom: 350);
      await tester.pumpAndSettle();
      for (var i = 0; i < 10; i++) {
        await input(tester, '\n');
        await input(tester, '\n');
        await input(
          tester,
          'A new paragraph number $i with a few more thoughts to capture.',
        );
        expectVisible(tester);
      }
      expect(container.read(notesProvider).single.blocks.length, 11);
      tester.view.physicalSize = const Size(800, 440);
      tester.view.viewInsets = const FakeViewPadding(bottom: 190);
      await tester.pumpAndSettle();
      expectVisible(tester);
      await input(tester, ' Still visible in landscape.');
      expectVisible(tester);
    },
  );
  testWidgetsAtFixedTime(
    'keyboard opening waits for the final inset and reveals the caret once',
    (tester) async {
      await open(
        tester,
        Note(
          title: 'One keyboard reveal',
          blocks: [
            NoteBlock.text(List.generate(18, (i) => 'Detail $i').join('\n')),
            NoteBlock.text('The active line'),
          ],
        ),
      );
      final editor = tester
          .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
          .last;
      editor.focusNode.requestFocus();
      final selection = TextSelection.collapsed(
        offset: editor.controller.document.length - 1,
      );
      editor.controller.updateSelection(selection, q.ChangeSource.local);
      await tester.pumpAndSettle();

      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final before = scroll.offset;
      final dockHeight = tester.getSize(find.byType(FormattingToolbar)).height;
      expect(caretRect(tester).bottom, greaterThan(540));
      // The final inset pushes the safe position a few pixels above midpoint.
      // Revealing against the earlier frames causes a second small correction.
      final finalInset = 460 - dockHeight - 24 + 6;
      for (var i = 0; i <= 12; i++) {
        tester.view.viewInsets = FakeViewPadding(
          bottom: 285 + (finalInset + 4 - 285) * i / 12,
        );
        await tester.pump(const Duration(milliseconds: 16));
        expect(scroll.offset, closeTo(before, .5), reason: 'IME frame $i');
      }

      // The keyboard can settle a few pixels below its highest frame.
      tester.view.viewInsets = FakeViewPadding(bottom: finalInset);
      await tester.pump(const Duration(milliseconds: 64));
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 75));
      final moving = scroll.offset;
      expect(moving, greaterThan(before));
      await tester.pump(const Duration(milliseconds: 75));
      final revealed = scroll.offset;
      expect(revealed, greaterThan(moving));
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(revealed, .5));
      expectVisible(tester);
      expect(editor.controller.selection, selection);
    },
  );

  testWidgetsAtFixedTime(
    'a covered line reveals at phone midpoint and the final line cannot scroll to the header',
    (tester) async {
      // Stored spacing on the final block applies when a following block is
      // added; it must not push the last line toward the top at scroll end.
      final last = NoteBlock.text('The final thought').copyWith(gapAfter: 240);
      await open(
        tester,
        Note(
          title: 'Comfortable writing',
          blocks: [
            NoteBlock.text(List.generate(18, (i) => 'Detail $i').join('\n')),
            last,
          ],
        ),
      );
      final end = tester
          .widgetList<q.QuillEditor>(find.byType(q.QuillEditor))
          .last;
      end.focusNode.requestFocus();
      end.controller.updateSelection(
        TextSelection.collapsed(offset: end.controller.document.length - 1),
        q.ChangeSource.local,
      );
      await tester.pumpAndSettle();
      final scroll = tester
          .widget<CustomScrollView>(find.byType(CustomScrollView))
          .controller!;
      final before = scroll.offset;
      expect(caretRect(tester).bottom, greaterThan(540));
      tester.view.viewInsets = const FakeViewPadding(bottom: 340);
      await tester.pump(const Duration(milliseconds: 64));
      expect(scroll.offset, closeTo(before, .5));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 64));
      final movingOffset = scroll.offset;
      expect(movingOffset, greaterThan(before));
      await tester.pumpAndSettle();
      expect(scroll.offset, greaterThan(movingOffset));
      expect(caretRect(tester).bottom, closeTo(460, 12));
      expectVisible(tester);
      final revealed = scroll.offset;
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(revealed, .5));
      scroll.jumpTo(scroll.position.maxScrollExtent);
      await tester.pumpAndSettle();
      final finalBlock = tester.getRect(
        find.byKey(ValueKey('block-surface-${last.id}')),
      );
      expect(finalBlock.bottom, inInclusiveRange(430, 480));
      expect(finalBlock.top, greaterThan(400));
      // An unusually tall IME needs extra tail space, without a jump on close.
      end.focusNode.requestFocus();
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 510);
      await tester.pumpAndSettle();
      expectVisible(tester);
      final tallImeOffset = scroll.offset;
      tester.view.viewInsets = FakeViewPadding.zero;
      await tester.pumpAndSettle();
      expect(scroll.offset, closeTo(tallImeOffset, .5));
      expect(tester.takeException(), isNull);
    },
  );
}
